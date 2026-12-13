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

-- Only bonus clicks get these extra grants. Never alter normal founding.
-- In Prehistoric Era, a shared one-time marker would suppress later builders.
-- Choose one civilian per click instead, without touching that marker.
DELETE FROM AWIP_Rewards
WHERE BeliefType = 'BELIEF_FERTILITY_RITES'
  AND ModifierId IN ('PR_FRIT_SET_MARK','PR_FRIT_GRANT_TRIBES','PR_FRIT_GRANT_BUILDER');

CREATE TEMP TABLE AWIP_Civilians (BeliefType TEXT, UnitType TEXT);
INSERT INTO AWIP_Civilians VALUES
  ('BELIEF_RELIGIOUS_SETTLEMENTS','UNIT_SETTLER'),
  ('BELIEF_FERTILITY_RITES','UNIT_BUILDER');
INSERT INTO AWIP_Civilians SELECT 'BELIEF_FERTILITY_RITES','UNIT_PR_TRIBESPERSON'
WHERE EXISTS (SELECT 1 FROM Modifiers WHERE ModifierId='PR_FRIT_GRANT_TRIBES');
DELETE FROM AWIP_Civilians
WHERE NOT EXISTS (SELECT 1 FROM Units u WHERE u.UnitType=AWIP_Civilians.UnitType)
   OR NOT EXISTS (SELECT 1 FROM Beliefs b WHERE b.BeliefType=AWIP_Civilians.BeliefType)
   OR EXISTS (SELECT 1 FROM AWIP_Rewards r JOIN Modifiers m USING(ModifierId)
              WHERE r.BeliefType=AWIP_Civilians.BeliefType
              AND m.ModifierType='MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL');

INSERT INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent)
SELECT 'AWIP_'||UnitType,'MODIFIER_PLAYER_GRANT_UNIT_IN_CAPITAL',1,1 FROM AWIP_Civilians;
INSERT INTO ModifierArguments (ModifierId, Name, Value)
SELECT 'AWIP_'||UnitType, 'UnitType', UnitType FROM AWIP_Civilians
UNION ALL SELECT 'AWIP_'||UnitType, 'Amount','1' FROM AWIP_Civilians
UNION ALL SELECT 'AWIP_'||UnitType, 'AllowUniqueOverride','false' FROM AWIP_Civilians;
INSERT INTO AWIP_Rewards SELECT BeliefType, 'AWIP_'||UnitType FROM AWIP_Civilians;
DROP TABLE temp.AWIP_Civilians;
