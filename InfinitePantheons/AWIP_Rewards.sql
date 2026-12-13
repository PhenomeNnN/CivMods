-- The normal belief belongs to a pantheon and selects followers worldwide.
-- Give extra copies only to the requesting player's empire. Leave the final
-- pantheon and all of the original belief / modifier links intact.
CREATE TABLE AWIP_Rewards (
    BeliefType TEXT NOT NULL,
    ModifierId TEXT NOT NULL,
    PRIMARY KEY (BeliefType, ModifierId)
);

CREATE TEMP TABLE AWIP_Cities AS
SELECT DISTINCT b.BeliefType, m.ModifierId, d.EffectType
FROM Beliefs b
JOIN BeliefModifiers bm ON bm.BeliefType = b.BeliefType
JOIN Modifiers m ON m.ModifierId = bm.ModifierId
JOIN DynamicModifiers d ON d.ModifierType = m.ModifierType
WHERE b.BeliefClassType = 'BELIEF_CLASS_PANTHEON'
  AND d.CollectionType = 'COLLECTION_ALL_CITIES'
  AND m.SubjectRequirementSetId = 'CITY_FOLLOWS_PANTHEON_REQUIREMENTS'
  AND m.OwnerRequirementSetId IS NULL;

INSERT INTO Types (Type, Kind)
SELECT DISTINCT 'MODIFIER_AWIP_' || EffectType, 'KIND_MODIFIER' FROM AWIP_Cities;

INSERT INTO DynamicModifiers (ModifierType, CollectionType, EffectType)
SELECT DISTINCT 'MODIFIER_AWIP_' || EffectType, 'COLLECTION_PLAYER_CITIES', EffectType
FROM AWIP_Cities;

INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable)
SELECT DISTINCT 'AWIP_' || c.ModifierId, 'MODIFIER_AWIP_' || c.EffectType,
       m.RunOnce, m.NewOnly, m.Permanent, m.Repeatable
FROM AWIP_Cities c JOIN Modifiers m ON m.ModifierId = c.ModifierId;

INSERT INTO ModifierArguments (ModifierId, Name, Type, Value, Extra, SecondExtra)
SELECT 'AWIP_' || ModifierId, Name, Type, Value, Extra, SecondExtra
FROM ModifierArguments WHERE ModifierId IN (SELECT ModifierId FROM AWIP_Cities);

INSERT INTO ModifierStrings (ModifierId, Context, Text)
SELECT 'AWIP_' || ModifierId, Context, Text
FROM ModifierStrings WHERE ModifierId IN (SELECT ModifierId FROM AWIP_Cities);

INSERT INTO AWIP_Rewards SELECT BeliefType, 'AWIP_' || ModifierId FROM AWIP_Cities;
DROP TABLE temp.AWIP_Cities;

-- Unwrap player bonuses, retaining their own requirements, including GS
-- capital grants. Never attach the all-players selector to one player.
INSERT OR IGNORE INTO AWIP_Rewards
SELECT b.BeliefType, reward.ModifierId
FROM Beliefs b
JOIN BeliefModifiers bm ON bm.BeliefType = b.BeliefType
JOIN Modifiers m ON m.ModifierId = bm.ModifierId
JOIN ModifierArguments a ON a.ModifierId = m.ModifierId AND a.Name = 'ModifierId'
JOIN Modifiers reward ON reward.ModifierId = a.Value
JOIN DynamicModifiers d ON d.ModifierType = reward.ModifierType
WHERE b.BeliefClassType = 'BELIEF_CLASS_PANTHEON'
  AND m.ModifierType = 'MODIFIER_ALL_PLAYERS_ATTACH_MODIFIER'
  AND m.SubjectRequirementSetId = 'PLAYER_HAS_PANTHEON_REQUIREMENTS'
  AND m.OwnerRequirementSetId IS NULL
  AND (d.CollectionType = 'COLLECTION_OWNER' OR d.CollectionType GLOB 'COLLECTION_PLAYER_*');
