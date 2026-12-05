using System.Data;
using System.Security.Claims;
using _60SecAI.Api.Dtos;
using _60SecAI.Api.Security;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace _60SecAI.Api.Controllers;

/// <summary>
/// Factures fournisseur. Même flux que les factures client (SalesController) :
/// liste (s0023GetSuppliersInvoices), détail (s0038/s0039) et « Payé »
/// (s0714GetSupplierInvoicePaid, sens DECAISSEMENT).
/// </summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class SuppliersController : ControllerBase
{
	private readonly string _connectionString;

	public SuppliersController(IConfiguration configuration)
	{
		_connectionString = configuration.GetConnectionString("Default")
			?? throw new InvalidOperationException("Chaîne de connexion 'Default' absente.");
	}

	private Guid CompanyGuid =>
		Guid.TryParse(User.FindFirstValue(TokenService.CompanyClaim), out var g) ? g : Guid.Empty;

	/// <summary>StatutPaiement (procédure) → statut de l'app.</summary>
	private static string MapStatus(string? statut) => statut?.ToUpperInvariant() switch
	{
		"PAYEE" => "Collected",   // payée
		"EN_RETARD" => "Overdue", // en retard
		_ => "Receivable",        // OUVERTE, PARTIELLE… = à payer
	};

	/// <summary>
	/// Liste des factures fournisseur (s0023GetSuppliersInvoices), optionnellement filtrées par status
	/// (Collected | Overdue | Receivable). Sans filtre = toutes.
	/// </summary>
	[HttpGet("invoices")]
	public async Task<ActionResult<IEnumerable<InvoiceDto>>> GetInvoices([FromQuery] string? status)
	{
		var invoices = await LoadInvoicesAsync();

		if (!string.IsNullOrWhiteSpace(status))
		{
			invoices = invoices
				.Where(i => string.Equals(i.Status, status, StringComparison.OrdinalIgnoreCase))
				.ToList();
		}

		return Ok(invoices.OrderByDescending(i => i.IssuedOn));
	}

	/// <summary>Résumé fournisseur : Payé / En retard / À payer (mêmes buckets que le client).</summary>
	[HttpGet("summary")]
	public async Task<ActionResult<SalesSummaryDto>> GetSummary()
	{
		var invoices = await LoadInvoicesAsync();
		decimal Sum(string s) => invoices.Where(i => i.Status == s).Sum(i => i.Amount);

		return Ok(new SalesSummaryDto(
			Overdue: Sum("Overdue"),
			Collected: Sum("Collected"),
			Receivable: Sum("Receivable")));
	}

	/// <summary>Liste des fournisseurs pour le sélecteur (s0011Getsuppliers).</summary>
	[HttpGet("lookup")]
	public async Task<ActionResult<IEnumerable<ClientLookupDto>>> GetSuppliers()
	{
		var list = new List<ClientLookupDto>();

		await using var conn = new SqlConnection(_connectionString);
		await conn.OpenAsync();
		await using var cmd = new SqlCommand("s0011Getsuppliers", conn) { CommandType = CommandType.StoredProcedure };
		cmd.Parameters.AddWithValue("@CompanyGUID", CompanyGuid);
		cmd.Parameters.AddWithValue("@Search", string.Empty);

		await using var reader = await cmd.ExecuteReaderAsync();
		var cols = ColumnSet(reader);
		var idIdx = Ordinal(reader, cols, "Id");
		var guidIdx = Ordinal(reader, cols, "PartyGUID");
		var nameIdx = Ordinal(reader, cols, "DisplayName", "Name");

		while (await reader.ReadAsync())
		{
			var id = idIdx is int ii && !reader.IsDBNull(ii) ? Convert.ToInt32(reader.GetValue(ii)) : 0;
			var guid = guidIdx is int gi && !reader.IsDBNull(gi) ? reader.GetGuid(gi) : Guid.Empty;
			var name = StripHtml(ReadString(reader, nameIdx, "Fournisseur"));
			list.Add(new ClientLookupDto(id, guid, name));
		}

		return Ok(list);
	}

	/// <summary>
	/// Crée une facture fournisseur (brouillon) via s0040SaveInvoiceItems (@DocumentType='FOURNISSEUR',
	/// DocumentTypeId=2). Même TVP et même logique que la facture client.
	/// </summary>
	[HttpPost("invoices")]
	public async Task<ActionResult<CreateInvoiceResult>> CreateInvoice([FromBody] CreateInvoiceRequest request)
	{
		if (request.PartyGUID == Guid.Empty || request.Lines is null || request.Lines.Count == 0)
		{
			return BadRequest(new { message = "Fournisseur et au moins une ligne sont requis." });
		}

		// Le PartyGUID vient du corps de la requête : le tiers doit être à la compagnie du jeton.
		if (!await Ownership.OwnsPartyAsync(_connectionString, CompanyGuid, request.PartyGUID))
		{
			return BadRequest(new { message = "Fournisseur inconnu." });
		}

		var items = BuildItemsTable(request.Lines);

		await using var conn = new SqlConnection(_connectionString);
		await conn.OpenAsync();
		await using var cmd = new SqlCommand("s0040SaveInvoiceItems", conn) { CommandType = CommandType.StoredProcedure };
		cmd.Parameters.AddWithValue("@InvoiceId", 0);
		cmd.Parameters.AddWithValue("@toPost", 0);
		cmd.Parameters.AddWithValue("@PartyGUID", request.PartyGUID);
		cmd.Parameters.AddWithValue("@DueDate", request.DueDate.ToDateTime(TimeOnly.MinValue));
		cmd.Parameters.AddWithValue("@IssueDate", request.IssueDate.ToDateTime(TimeOnly.MinValue));
		cmd.Parameters.AddWithValue("@DocumentType", "FOURNISSEUR");
		cmd.Parameters.AddWithValue("@CompanyGUID", CompanyGuid);
		cmd.Parameters.Add(new SqlParameter("@Items", SqlDbType.Structured)
		{
			TypeName = "dbo.TVP_InvoiceItem_v6",
			Value = items,
		});

		var result = await cmd.ExecuteScalarAsync();
		var newId = result is null || result is DBNull ? 0 : Convert.ToInt32(result);

		if (newId > 0 && request.Latitude is double lat && request.Longitude is double lng)
		{
			await using var geo = new SqlCommand("s0717SetInvoiceGeolocation", conn) { CommandType = CommandType.StoredProcedure };
			geo.Parameters.AddWithValue("@InvoiceId", newId);
			geo.Parameters.AddWithValue("@Latitude", lat);
			geo.Parameters.AddWithValue("@Longitude", lng);
			await geo.ExecuteNonQueryAsync();
		}

		return Ok(new CreateInvoiceResult(newId));
	}

	/// <summary>Construit le TVP des lignes (mêmes colonnes/ordre que l'app web).</summary>
	private static DataTable BuildItemsTable(IReadOnlyList<CreateInvoiceLine> lines)
	{
		var dt = new DataTable();
		dt.Columns.Add("Id", typeof(int));
		dt.Columns.Add("ProductId", typeof(int));
		dt.Columns.Add("ProductName", typeof(string));
		dt.Columns.Add("AccountId", typeof(int));
		dt.Columns.Add("AccountName", typeof(string));
		dt.Columns.Add("Description", typeof(string));
		dt.Columns.Add("Qty", typeof(double));
		dt.Columns.Add("UnitPrice", typeof(double));
		dt.Columns.Add("Amount", typeof(double));
		dt.Columns.Add("Dirty", typeof(int));
		dt.Columns.Add("Deleted", typeof(int));
		dt.Columns.Add("Ordre", typeof(int));
		dt.Columns.Add("TaxeStatus", typeof(int));

		for (var i = 0; i < lines.Count; i++)
		{
			var line = lines[i];
			var amount = Math.Round(line.Qty * line.UnitPrice, 2);
			dt.Rows.Add(
				-(i + 1),               // Id : négatif = nouvelle ligne
				0,                      // ProductId
				DBNull.Value,           // ProductName
				0,                      // AccountId
				DBNull.Value,           // AccountName
				line.Description ?? string.Empty,
				(double)line.Qty,
				(double)line.UnitPrice,
				(double)amount,
				1,                      // Dirty
				0,                      // Deleted
				i + 1,                  // Ordre
				line.TaxeStatus <= 0 ? 1 : line.TaxeStatus);
		}

		return dt;
	}

	/// <summary>Détail d'une facture fournisseur : en-tête (s0038) + lignes (s0039) + payé (s0714).</summary>
	[HttpGet("invoices/{id:int}")]
	public async Task<ActionResult<InvoiceDetailDto>> GetInvoice(int id)
	{
		// Le numéro vient de l'adresse : la facture doit être à la compagnie du jeton.
		if (!await Ownership.OwnsDocumentAsync(_connectionString, CompanyGuid, id))
		{
			return NotFound();
		}

		await using var conn = new SqlConnection(_connectionString);
		await conn.OpenAsync();

		// ----- En-tête -----
		string number = string.Empty, name = "Fournisseur", address = string.Empty, note = string.Empty, po = string.Empty;
		decimal subTotal = 0, tps = 0, tvq = 0, total = 0;
		DateTime? issued = null, due = null;
		var found = false;

		await using (var cmd = new SqlCommand("s0038GetInvoiceById", conn) { CommandType = CommandType.StoredProcedure })
		{
			cmd.Parameters.AddWithValue("@InvoiceId", id);
			cmd.Parameters.AddWithValue("@CompanyGUID", CompanyGuid);   // T462 : la facture de cette compagnie seulement
			await using var reader = await cmd.ExecuteReaderAsync();
			var cols = ColumnSet(reader);
			if (await reader.ReadAsync())
			{
				found = true;
				number = StripHtml(ReadString(reader, Ordinal(reader, cols, "DocumentNumber", "RefNo"), string.Empty));
				name = StripHtml(ReadString(reader, Ordinal(reader, cols, "Name", "DisplayName"), "Fournisseur"));
				address = StripHtml(ReadString(reader, Ordinal(reader, cols, "FullName"), string.Empty));
				subTotal = ReadDecimal(reader, Ordinal(reader, cols, "SubTotal"));
				tps = ReadDecimal(reader, Ordinal(reader, cols, "TPS"));
				tvq = ReadDecimal(reader, Ordinal(reader, cols, "TVQ"));
				total = ReadDecimal(reader, Ordinal(reader, cols, "Total"));
				note = StripHtml(ReadString(reader, Ordinal(reader, cols, "Note"), string.Empty));
				po = StripHtml(ReadString(reader, Ordinal(reader, cols, "PoNumber"), string.Empty));
				issued = ReadDate(reader, Ordinal(reader, cols, "IssueDate", "DocumentDate"));
				due = ReadDate(reader, Ordinal(reader, cols, "DueDate"));
			}
		}

		if (!found)
		{
			return NotFound();
		}

		// ----- Payé / Reste à payer (DECAISSEMENT) -----
		decimal paid = 0;
		await using (var cmd = new SqlCommand("s0714GetSupplierInvoicePaid", conn) { CommandType = CommandType.StoredProcedure })
		{
			cmd.Parameters.AddWithValue("@InvoiceId", id);
			var result = await cmd.ExecuteScalarAsync();
			if (result is not null && result is not DBNull)
			{
				paid = Convert.ToDecimal(result);
			}
		}

		var balance = total - paid;

		// ----- Lignes -----
		var lines = new List<InvoiceLineDto>();
		await using (var cmd = new SqlCommand("s0039GetInvoiceItems", conn) { CommandType = CommandType.StoredProcedure })
		{
			cmd.Parameters.AddWithValue("@InvoiceId", id);
			await using var reader = await cmd.ExecuteReaderAsync();
			var cols = ColumnSet(reader);
			var descIdx = Ordinal(reader, cols, "Description");
			var qtyIdx = Ordinal(reader, cols, "Qty", "Nombre");
			var priceIdx = Ordinal(reader, cols, "UnitPrice", "Prix");
			var amountIdx = Ordinal(reader, cols, "Amount", "Montant");

			while (await reader.ReadAsync())
			{
				lines.Add(new InvoiceLineDto(
					StripHtml(ReadString(reader, descIdx, string.Empty)),
					ReadDecimal(reader, qtyIdx),
					ReadDecimal(reader, priceIdx),
					ReadDecimal(reader, amountIdx)));
			}
		}

		// ----- Géolocalisation -----
		double? latitude = null, longitude = null;
		await using (var geoCmd = new SqlCommand("s0718GetInvoiceGeolocation", conn) { CommandType = CommandType.StoredProcedure })
		{
			geoCmd.Parameters.AddWithValue("@InvoiceId", id);
			await using var geoReader = await geoCmd.ExecuteReaderAsync();
			if (await geoReader.ReadAsync())
			{
				if (!geoReader.IsDBNull(0)) latitude = Convert.ToDouble(geoReader.GetValue(0));
				if (!geoReader.IsDBNull(1)) longitude = Convert.ToDouble(geoReader.GetValue(1));
			}
		}

		return Ok(new InvoiceDetailDto(
			id, number, name, address,
			issued.HasValue ? DateOnly.FromDateTime(issued.Value) : DateOnly.FromDateTime(DateTime.Today),
			due.HasValue ? DateOnly.FromDateTime(due.Value) : DateOnly.FromDateTime(DateTime.Today),
			subTotal, tps, tvq, total, paid, balance, note, po, lines, latitude, longitude));
	}

	private async Task<List<InvoiceDto>> LoadInvoicesAsync()
	{
		var list = new List<InvoiceDto>();

		await using var conn = new SqlConnection(_connectionString);
		await conn.OpenAsync();
		await using var cmd = new SqlCommand("s0023GetSuppliersInvoices", conn) { CommandType = CommandType.StoredProcedure };
		cmd.Parameters.AddWithValue("@CompanyGUID", CompanyGuid);
		cmd.Parameters.AddWithValue("@Search", string.Empty);

		await using var reader = await cmd.ExecuteReaderAsync();
		var cols = ColumnSet(reader);
		var idIdx = Ordinal(reader, cols, "Id");
		var numberIdx = Ordinal(reader, cols, "DocumentNumber", "RefNo", "NoFacture", "Numero");
		var nameIdx = Ordinal(reader, cols, "DisplayName", "Name", "NomFournisseur", "Fournisseur", "Nom");
		var emailIdx = Ordinal(reader, cols, "Email", "Courriel");
		var descIdx = Ordinal(reader, cols, "Description", "Note");
		var amountIdx = Ordinal(reader, cols, "Total", "Montant");
		var statutIdx = Ordinal(reader, cols, "StatutPaiement", "Statut");
		var issuedIdx = Ordinal(reader, cols, "DocumentDate", "IssueDate", "DateFacture");
		var dueIdx = Ordinal(reader, cols, "DueDate", "DateEcheance");

		while (await reader.ReadAsync())
		{
			var id = idIdx is int ii && !reader.IsDBNull(ii) ? Convert.ToInt32(reader.GetValue(ii)) : 0;
			var number = StripHtml(ReadString(reader, numberIdx, string.Empty));
			var name = StripHtml(ReadString(reader, nameIdx, "Fournisseur"));
			var email = StripHtml(ReadString(reader, emailIdx, string.Empty));
			var desc = StripHtml(ReadString(reader, descIdx, string.Empty));
			var amount = ReadDecimal(reader, amountIdx);
			var status = MapStatus(ReadString(reader, statutIdx, string.Empty));
			var issued = ReadDate(reader, issuedIdx);
			var due = ReadDate(reader, dueIdx);

			list.Add(new InvoiceDto(
				id, number, name, email, desc, amount, status,
				issued.HasValue ? DateOnly.FromDateTime(issued.Value) : DateOnly.FromDateTime(DateTime.Today),
				due.HasValue ? DateOnly.FromDateTime(due.Value) : (issued.HasValue ? DateOnly.FromDateTime(issued.Value) : DateOnly.FromDateTime(DateTime.Today))));
		}

		return list;
	}

	// ----- Lecture défensive (colonnes de vue inconnues) -----
	private static HashSet<string> ColumnSet(SqlDataReader reader)
	{
		var set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
		for (var i = 0; i < reader.FieldCount; i++)
		{
			set.Add(reader.GetName(i));
		}

		return set;
	}

	private static int? Ordinal(SqlDataReader reader, HashSet<string> cols, params string[] candidates)
	{
		foreach (var name in candidates)
		{
			if (cols.Contains(name))
			{
				return reader.GetOrdinal(name);
			}
		}

		return null;
	}

	private static decimal ReadDecimal(SqlDataReader reader, int? idx)
		=> idx is int i && !reader.IsDBNull(i) ? Convert.ToDecimal(reader.GetValue(i)) : 0m;

	private static string ReadString(SqlDataReader reader, int? idx, string fallback)
		=> idx is int i && !reader.IsDBNull(i) ? reader.GetValue(i).ToString() ?? fallback : fallback;

	private static DateTime? ReadDate(SqlDataReader reader, int? idx)
		=> idx is int i && !reader.IsDBNull(i) ? Convert.ToDateTime(reader.GetValue(i)) : null;

	/// <summary>Retire les balises HTML et décode les entités (certaines colonnes contiennent du HTML).</summary>
	private static string StripHtml(string? value)
	{
		if (string.IsNullOrEmpty(value))
		{
			return string.Empty;
		}

		var noTags = System.Text.RegularExpressions.Regex.Replace(value, "<[^>]+>", " ");
		var decoded = System.Net.WebUtility.HtmlDecode(noTags);
		return System.Text.RegularExpressions.Regex.Replace(decoded, "\\s+", " ").Trim();
	}
}
