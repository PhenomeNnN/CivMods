"""Check both query orders entirely in memory. Optional --db and --dwr are read-only."""
import argparse
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIX = (ROOT / "MultiplayerSyncGuard/MPG_Harvest.sql").read_text(encoding="utf-8")
MP = ROOT / "DistrictResourcesMP/Data/Harvest.sql"


def fixture(con):
    con.executescript("""
        CREATE TABLE Technologies(TechnologyType TEXT PRIMARY KEY);
        INSERT INTO Technologies VALUES ('TECH_MINING'),('TECH_ASTROLOGY'),
            ('TECH_SHIPBUILDING'),('TECH_BRONZE_WORKING'),('TECH_MASONRY'),('TECH_CUSTOM');
        CREATE TABLE Resources(ResourceType TEXT PRIMARY KEY, ResourceClassType TEXT,
            SeaFrequency INTEGER, PrereqTech TEXT, PrereqCivic TEXT);
        CREATE TABLE Resource_YieldChanges(ResourceType TEXT, YieldType TEXT,
            YieldChange INTEGER, PRIMARY KEY(ResourceType, YieldType));
        CREATE TABLE Improvement_ValidResources(ImprovementType TEXT, ResourceType TEXT,
            PRIMARY KEY(ImprovementType, ResourceType));
        CREATE TABLE Resource_Harvests(ResourceType TEXT, YieldType TEXT, Amount INTEGER,
            PrereqTech TEXT REFERENCES Technologies(TechnologyType), PRIMARY KEY(ResourceType, YieldType));
        CREATE TABLE Civics(CivicType TEXT, Cost INTEGER);
        CREATE TABLE Yields(YieldType TEXT);
        PRAGMA foreign_keys=ON;
    """)
    for name in ("MINE", "OCEAN", "MULTI", "OVERRIDE", "CUSTOM", "NULL", "OTHER", "STRATEGIC"):
        con.execute("INSERT INTO Resources VALUES (?,?,?,'TECH_MINING',NULL)",
                    (name, "RESOURCECLASS_" + ("STRATEGIC" if name == "STRATEGIC" else "LUXURY"),
                     int(name == "OCEAN")))
        con.execute("INSERT INTO Resource_YieldChanges VALUES (?,'YIELD_GOLD',1)", (name,))
        last = "QUARRY" if name == "MULTI" else "Z_MOD" if name == "OCEAN" else "MINE"
        for improvement in (last, "CAMP"):
            con.execute("INSERT INTO Improvement_ValidResources VALUES (?,?)",
                        ("IMPROVEMENT_" + improvement, name))
    con.execute("INSERT INTO Resource_YieldChanges VALUES ('MULTI','YIELD_FAITH',2)")


def copy_rules(con, source):
    db = sqlite3.connect(source.resolve().as_uri() + "?mode=ro", uri=True)
    try:
        for name in ("Resources", "Resource_YieldChanges", "Improvement_ValidResources",
                     "Resource_Harvests", "Technologies", "Civics", "Yields"):
            schema = db.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name=?",
                                (name,)).fetchone()[0]
            con.execute(schema)
            rows = db.execute("SELECT * FROM " + name)
            params = ",".join("?" for _ in rows.description)
            con.executemany(f"INSERT INTO {name} VALUES ({params})", rows)
    finally:
        db.close()


def read_rows(con):
    return {(r, y): (amount, tech) for r, y, amount, tech in con.execute(
        "SELECT ResourceType, YieldType, Amount, PrereqTech FROM Resource_Harvests")}


def run(reverse, script, source=None):
    con = sqlite3.connect(":memory:")
    try:
        con.execute("CREATE TABLE GlobalParameters(Name TEXT PRIMARY KEY, Value TEXT)")
        if source:
            copy_rules(con, source)
        else:
            fixture(con)
        con.execute(f"PRAGMA reverse_unordered_selects={int(reverse)}")
        previous = read_rows(con)
        con.executescript(script.read_text(encoding="utf-8-sig", errors="replace"))
        if script == MP:
            loaded = read_rows(con)
            assert previous.items() <= loaded.items()
            con.executescript(script.read_text(encoding="utf-8-sig"))
            assert loaded == read_rows(con)
            assert not con.execute("SELECT name FROM sqlite_temp_master WHERE name LIKE 'DWRMP_%'").fetchall()
        if not source:
            con.executescript("""
                UPDATE Resource_Harvests SET PrereqTech='TECH_CUSTOM' WHERE ResourceType='CUSTOM';
                UPDATE Resource_Harvests SET PrereqTech=NULL WHERE ResourceType='NULL';
                UPDATE Resource_Harvests SET PrereqTech='TECH_ASTROLOGY',Amount=517 WHERE ResourceType='OVERRIDE';
                UPDATE Resource_Harvests SET PrereqTech='TECH_ASTROLOGY' WHERE ResourceType='STRATEGIC';
                DELETE FROM Resource_Harvests WHERE ResourceType='OTHER';
                INSERT INTO Resource_Harvests VALUES ('OTHER','YIELD_UNRELATED',30,'TECH_ASTROLOGY');
            """)
        before = read_rows(con)
        con.executescript(FIX)
        after = read_rows(con)
        assert before.keys() == after.keys()
        assert all(before[k][0] == after[k][0] for k in before)
        count = con.total_changes
        con.executescript(FIX)
        assert con.total_changes == count and read_rows(con) == after
        assert not con.execute("SELECT name FROM sqlite_temp_master WHERE name LIKE 'MPG_DWR_%'").fetchall()
        if not source:
            assert after["MINE", "YIELD_GOLD"] == (30, "TECH_MINING")
            assert after["OCEAN", "YIELD_GOLD"] == (30, "TECH_SHIPBUILDING")
            assert after["MULTI", "YIELD_FAITH"] == (26, "TECH_MASONRY")
            assert after["MULTI", "YIELD_GOLD"] == (15, "TECH_MASONRY")
            for k in before:
                if k[0] in ("OVERRIDE", "CUSTOM", "NULL", "OTHER", "STRATEGIC"):
                    assert before[k] == after[k], k
        return before, after
    finally:
        con.close()


def check(script, source=None):
    a, fixed_a = run(False, script, source)
    b, fixed_b = run(True, script, source)
    diff = [k for k in a if a[k] != b[k]]
    assert fixed_a == fixed_b
    if script == MP:
        assert not diff and a == fixed_a, "MP must be stable even without Sync Guard"
        print(f"PASS MP standalone and Sync Guard: {len(a)} rows in both orders")
        return
    if not source:
        assert diff, "Fixture must exercise conflicting prerequisites"
    print(f"PASS {source.name if source else 'fixture'}: {len(a)} rows, "
          f"{len(diff)} conflicting rows across {len({k[0] for k in diff})} resources -> 0, "
          f"normal-order changes: {sum(a[k] != fixed_a[k] for k in a)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, help="DebugGameplay.sqlite without Coexistence already applied")
    parser.add_argument("--dwr", type=Path, default=None, help="DWR_Modifier.sql from Coexistence")
    args = parser.parse_args()
    if args.dwr: check(args.dwr)
    check(MP)
    if args.db:
        if args.dwr: check(args.dwr, args.db)
        check(MP, args.db)
