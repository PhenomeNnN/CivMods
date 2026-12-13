-- Coexistence MP. Pick exactly one improvement per luxury, independent
-- of SQL query order. Keep the same choice as Sync Guard's MP profile.
CREATE TEMP TABLE DWRMP_Tech (Kind TEXT PRIMARY KEY, Unlock TEXT NOT NULL);
INSERT INTO DWRMP_Tech VALUES
  ('IMPROVEMENT_CAMP',          'TECH_ASTROLOGY'),
  ('IMPROVEMENT_FARM',          'TECH_POTTERY'),
  ('IMPROVEMENT_FISHING_BOATS', 'TECH_CELESTIAL_NAVIGATION'),
  ('IMPROVEMENT_MINE',          'TECH_MINING'),
  ('IMPROVEMENT_PASTURE',       'TECH_ANIMAL_HUSBANDRY'),
  ('IMPROVEMENT_PLANTATION',    'TECH_IRRIGATION'),
  ('IMPROVEMENT_QUARRY',        'TECH_MASONRY');

CREATE TEMP TABLE DWRMP_Payouts AS
SELECT r.ResourceType AS Deposit, y.YieldType AS Reward,
       CASE WHEN r.ResourceClassType='RESOURCECLASS_STRATEGIC'
            THEN r.PrereqTech
            ELSE COALESCE(t.Unlock, CASE WHEN r.SeaFrequency>0
                             THEN 'TECH_SHIPBUILDING' ELSE 'TECH_BRONZE_WORKING' END)
       END AS RequiredTech,
       CASE WHEN r.ResourceClassType='RESOURCECLASS_STRATEGIC'
            THEN 30 * CASE WHEN y.YieldChange BETWEEN 1 AND 3 THEN y.YieldChange ELSE 4 END
            WHEN y.YieldChange BETWEEN 1 AND 3
            THEN y.YieldChange * CASE y.YieldType
                  WHEN 'YIELD_FAITH' THEN 26 WHEN 'YIELD_GOLD' THEN 30 ELSE 20 END
            ELSE 90 END AS Payout
FROM Resource_YieldChanges y
JOIN Resources r USING (ResourceType)
LEFT JOIN (
    SELECT ResourceType, MAX(ImprovementType COLLATE BINARY) AS Kind
    FROM Improvement_ValidResources GROUP BY ResourceType
) i USING (ResourceType)
LEFT JOIN DWRMP_Tech t ON i.Kind=t.Kind
WHERE r.ResourceClassType='RESOURCECLASS_STRATEGIC'
   OR (r.ResourceClassType='RESOURCECLASS_LUXURY' AND i.Kind IS NOT NULL);

-- Only add missing rewards. Keep existing balance rules and foreign rows intact.
INSERT OR IGNORE INTO Resource_Harvests(ResourceType,YieldType,PrereqTech,Amount)
SELECT p.Deposit,p.Reward,p.RequiredTech,
       p.Payout / CASE WHEN counts.n>1 THEN 2 ELSE 1 END
FROM DWRMP_Payouts p
JOIN (SELECT Deposit, COUNT(*) AS n FROM DWRMP_Payouts GROUP BY Deposit) counts
  ON counts.Deposit=p.Deposit
WHERE p.RequiredTech IS NULL OR EXISTS (
    SELECT 1 FROM Technologies WHERE TechnologyType=p.RequiredTech);

INSERT OR IGNORE INTO Resource_Harvests(ResourceType,YieldType,PrereqTech,Amount)
SELECT ResourceType,YieldType,'TECH_ASTROLOGY',10
FROM Resources, Yields
WHERE ResourceClassType='RESOURCECLASS_LEY_LINE'
  AND YieldType IN ('YIELD_CULTURE','YIELD_FAITH','YIELD_GOLD','YIELD_PRODUCTION','YIELD_SCIENCE')
  AND EXISTS (SELECT 1 FROM Technologies WHERE TechnologyType='TECH_ASTROLOGY');

DROP TABLE temp.DWRMP_Payouts;
DROP TABLE temp.DWRMP_Tech;
