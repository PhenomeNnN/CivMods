-- Only loaded after Coexistence (or its MP edition). Its luxury harvest
-- INSERT OR REPLACE can select several improvements for a single harvest.
-- Define the last writer explicitly, using the improvement key's byte order.
CREATE TEMP TABLE MPG_DWR_Options AS
SELECT r.ResourceType, v.ImprovementType,
       CASE v.ImprovementType
         WHEN 'IMPROVEMENT_CAMP'          THEN 'TECH_ASTROLOGY'
         WHEN 'IMPROVEMENT_FARM'          THEN 'TECH_POTTERY'
         WHEN 'IMPROVEMENT_FISHING_BOATS' THEN 'TECH_CELESTIAL_NAVIGATION'
         WHEN 'IMPROVEMENT_MINE'          THEN 'TECH_MINING'
         WHEN 'IMPROVEMENT_PASTURE'       THEN 'TECH_ANIMAL_HUSBANDRY'
         WHEN 'IMPROVEMENT_PLANTATION'    THEN 'TECH_IRRIGATION'
         WHEN 'IMPROVEMENT_QUARRY'        THEN 'TECH_MASONRY'
         ELSE CASE WHEN r.SeaFrequency > 0 THEN 'TECH_SHIPBUILDING'
                   ELSE 'TECH_BRONZE_WORKING' END
       END AS Tech
FROM Resources r JOIN Improvement_ValidResources v ON v.ResourceType = r.ResourceType
WHERE r.ResourceClassType = 'RESOURCECLASS_LUXURY';

-- Snapshot the exact rows eligible for repair. Preserve later overrides,
-- including custom yields, amounts and techs outside the candidate set.
CREATE TEMP TABLE MPG_DWR_Fixes AS
SELECT h.ResourceType, h.YieldType, winner.Tech
FROM Resource_Harvests h
JOIN Resource_YieldChanges y ON y.ResourceType = h.ResourceType AND y.YieldType = h.YieldType
JOIN MPG_DWR_Options winner ON winner.ResourceType = h.ResourceType
JOIN Technologies t ON t.TechnologyType = winner.Tech
WHERE winner.ImprovementType = (
        SELECT MAX(o.ImprovementType COLLATE BINARY)
        FROM MPG_DWR_Options o WHERE o.ResourceType = h.ResourceType)
  AND h.PrereqTech <> winner.Tech
  AND EXISTS (SELECT 1 FROM MPG_DWR_Options o
              WHERE o.ResourceType = h.ResourceType AND o.Tech = h.PrereqTech)
  AND h.Amount = (
        CASE WHEN y.YieldChange IN (1, 2, 3) THEN y.YieldChange *
             CASE y.YieldType WHEN 'YIELD_GOLD' THEN 30 WHEN 'YIELD_FAITH' THEN 26 ELSE 20 END
             ELSE 90 END
        / CASE WHEN EXISTS (SELECT 1 FROM Resource_Harvests other
                             WHERE other.ResourceType = h.ResourceType AND other.YieldType <> h.YieldType)
               THEN 2 ELSE 1 END);

UPDATE Resource_Harvests
SET PrereqTech = (SELECT f.Tech FROM MPG_DWR_Fixes f
                  WHERE f.ResourceType = Resource_Harvests.ResourceType
                    AND f.YieldType = Resource_Harvests.YieldType)
WHERE EXISTS (SELECT 1 FROM MPG_DWR_Fixes f
              WHERE f.ResourceType = Resource_Harvests.ResourceType
                AND f.YieldType = Resource_Harvests.YieldType);

DROP TABLE temp.MPG_DWR_Fixes;
DROP TABLE temp.MPG_DWR_Options;
INSERT OR IGNORE INTO GlobalParameters (Name, Value) VALUES ('MPG_DWR_PROFILE', '1');
