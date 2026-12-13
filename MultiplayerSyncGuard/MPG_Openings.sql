-- Only pairs reproduced in a clean two-pass replay of Prehistoric Era 51.
-- Preserve intentional weights, difficulty bands, variants and other mods.
CREATE TEMP TABLE MPG_OpeningPairs (ListType TEXT, Item TEXT, PRIMARY KEY(ListType,Item));
INSERT INTO MPG_OpeningPairs VALUES
    ('AlexanderTechs','TECH_PR_HIDEWORKING'),
    ('AlexanderTechs','TECH_PR_HUNTING'),
    ('BarbarossaTechs','TECH_PR_HUNTING'),
    ('CurtinTechs','TECH_PR_FISHING'),
    ('CurtinTechs','TECH_PR_WATERCRAFT'),
    ('DidoTechs','TECH_PR_FISHING'),
    ('DidoTechs','TECH_PR_PITHOUSE'),
    ('DidoTechs','TECH_PR_WATERCRAFT'),
    ('GenghisTechs','TECH_PR_DOMESTICATION'),
    ('GenghisTechs','TECH_PR_HUNTING'),
    ('GitarjaTechs','TECH_PR_FISHING'),
    ('GitarjaTechs','TECH_PR_WATERCRAFT'),
    ('HaraldAltTechs','TECH_PR_FISHING'),
    ('HaraldAltTechs','TECH_PR_WATERCRAFT'),
    ('HaraldTechs','TECH_PR_FISHING'),
    ('HaraldTechs','TECH_PR_WATERCRAFT'),
    ('HoJoTechs','TECH_PR_FISHING'),
    ('JadwigaTechs','TECH_PR_HUNTING'),
    ('JayavarmanTechs','TECH_PR_AGRICULTURE'),
    ('KupeTechs','TECH_PR_FISHING'),
    ('KupeTechs','TECH_PR_WATERCRAFT'),
    ('LautaroTechs','TECH_PR_HUNTING'),
    ('MatthiasTechs','TECH_PR_PITHOUSE'),
    ('PR_ID_BATRIEU_TECHS','TECH_PR_HUNTING'),
    ('PR_ID_BOLIVAR_TECHS','TECH_PR_HUNTING'),
    ('PR_ID_GILGAMESH_TECHS','TECH_PR_HIDEWORKING'),
    ('PR_ID_GILGAMESH_TECHS','TECH_PR_HUNTING'),
    ('PR_ID_HAMMURABI_TECHS','TECH_PR_OBSERVATION'),
    ('PR_ID_LADYSIXSKY_TECHS','TECH_PR_AGRICULTURE'),
    ('PedroTechs','TECH_PR_GATHERING'),
    ('PeterTechs','TECH_PR_PITHOUSE'),
    ('PoundmakerTechs','TECH_PR_GATHERING'),
    ('ShakaTechs','TECH_PR_HIDEWORKING'),
    ('ShakaTechs','TECH_PR_HUNTING'),
    ('TokugawaTechs','TECH_PR_FISHING'),
    ('TomyrisTechs','TECH_PR_DOMESTICATION'),
    ('TomyrisTechs','TECH_PR_HUNTING'),
    ('WilhelminaTechs','TECH_PR_FISHING');

DELETE FROM AiFavoredItems WHERE rowid IN (
    SELECT MAX(a.rowid) FROM AiFavoredItems a
    JOIN MPG_OpeningPairs p ON a.ListType=p.ListType AND a.Item=p.Item
    WHERE EXISTS (SELECT 1 FROM AiLists l WHERE l.ListType=a.ListType AND l.System='Technologies')
    GROUP BY a.ListType,a.Item
    HAVING COUNT(*)=2 AND SUM(CASE WHEN a.Favored=1 AND a.Value=0
        AND a.StringVal IS NULL AND a.MinDifficulty IS NULL AND a.MaxDifficulty IS NULL
        AND a.TooltipString IS NULL THEN 1 ELSE 0 END)=2
);
DROP TABLE temp.MPG_OpeningPairs;
