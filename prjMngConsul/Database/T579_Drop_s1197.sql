-- T579 : suppression de s1197GetCorrectionExercice (T577)
-- Le lien « Prendre le ... comme début de l'exercice » a été retiré en T578 ;
-- la procédure ne sert plus.
IF OBJECT_ID(N'[dbo].[s1197GetCorrectionExercice]', N'P') IS NOT NULL
    DROP PROCEDURE [dbo].[s1197GetCorrectionExercice];
GO
