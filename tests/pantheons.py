"""Replay pantheon mappings against stock Civ VI and the installed GS XML."""
import sqlite3, sys, zlib
import xml.etree.ElementTree as ET
from pathlib import Path
src = Path(__file__).resolve().parents[1] / "InfinitePantheons"
game, cache = map(Path, sys.argv[1:])
manifest = ET.parse(src / "InfinitePantheons.modinfo")
files = {item.text for item in manifest.findall("./Files/File")}
assert files == {file.name for file in src.iterdir() if file.suffix != '.modinfo'}
assert manifest.findtext(".//LuaReplace") in files
ET.parse(src / "AWIP_Text.xml")
sql = (src / manifest.findtext(".//UpdateDatabase/File")).read_text(encoding="utf-8")
db = sqlite3.connect(cache.resolve().as_uri()+"?mode=ro", uri=True)
gs = game / "DLC/Expansion2/Data"

def add_expansion(conn):
    # Rebuild just the belief-related tables from the expansion. The debug
    # database at the front end lacks GS requirements and non-belief tables.
    remove = ET.parse(gs/"Expansion2_RemoveData.xml")
    for name in ("Beliefs","Modifiers","BeliefModifiers"):
        for row in remove.findall("./"+name+"/Delete"):
            key, value = next(iter(row.attrib.items()))
            conn.execute(f"DELETE FROM {name} WHERE {key}=?", (value,))
            if name == 'Modifiers':
                conn.execute("DELETE FROM ModifierArguments WHERE ModifierId=?", (value,))
    for row in ET.parse(gs/"Expansion2_Modifiers.xml").findall("./DynamicModifiers/Row"):
        conn.execute("INSERT OR IGNORE INTO DynamicModifiers (ModifierType, CollectionType, EffectType) VALUES (?,?,?)",
                     [row.findtext(k) for k in ("ModifierType","CollectionType","EffectType")])
    add = ET.parse(gs/"Expansion2_Beliefs.xml")
    for name in ("Beliefs","Modifiers","ModifierArguments","BeliefModifiers"):
        for row in add.findall("./"+name+"/Row"):
            data = {**row.attrib, **{c.tag:c.text for c in row}}
            for key in ("Permanent","RunOnce","Repeatable","NewOnly"):
                if key in data: data[key] = int(data[key]=="true")
            conn.execute(f"INSERT INTO {name} ({','.join(data)}) VALUES ({','.join('?'*len(data))})", list(data.values()))

for expansion in (False,True):
    c = sqlite3.connect(":memory:")
    db.backup(c)
    c.create_function("Make_Hash",1,lambda s:zlib.crc32(s.encode()))
    if expansion: add_expansion(c)
    c.commit()
    c.execute("PRAGMA foreign_keys=ON")
    base = c.execute("SELECT * FROM BeliefModifiers ORDER BY 1,2").fetchall()
    c.executescript(sql)
    assert c.execute("SELECT * FROM BeliefModifiers ORDER BY 1,2").fetchall() == base
    expected = dict(c.execute("""SELECT b.BeliefType,count(*) FROM Beliefs b
      JOIN BeliefModifiers USING(BeliefType) WHERE BeliefClassType='BELIEF_CLASS_PANTHEON'
      GROUP BY 1"""))
    actual = dict(c.execute("SELECT BeliefType,count(*) FROM AWIP_Rewards GROUP BY 1"))
    assert actual == expected, expected.items() ^ actual.items()
    assert len(actual) == (23 if expansion else 24)
    assert not c.execute("""SELECT r.* FROM AWIP_Rewards r LEFT JOIN Modifiers m USING(ModifierId)
      LEFT JOIN DynamicModifiers d USING(ModifierType) WHERE d.CollectionType IS NULL
      OR d.CollectionType GLOB 'COLLECTION_ALL_*'""").fetchall()
    grants = dict(c.execute("""SELECT BeliefType,a.Value FROM AWIP_Rewards
      JOIN ModifierArguments a USING(ModifierId) WHERE a.Name='UnitType'"""))
    assert grants == ({"BELIEF_RELIGIOUS_SETTLEMENTS":"UNIT_SETTLER",
        "BELIEF_FERTILITY_RITES":"UNIT_BUILDER"} if expansion else {}), grants
    assert actual["BELIEF_DANCE_OF_THE_AURORA"] == 2
    print("GS XML" if expansion else "Base",len(actual),"pantheons,",sum(actual.values()),"effects,",grants)
    c.close()
