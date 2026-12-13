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
assert manifest.find(".//UpdateText") is None
chooser = (src / manifest.findtext(".//LuaReplace")).read_text(encoding="utf-8")
assert not any(x in chooser for x in ("SetText(", "SetToolTip", "LOC_AWIP", "SetUpdate(", "eRClick"))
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
    load_beliefs(conn, gs/"Expansion2_Beliefs.xml")

def load_beliefs(conn, filename):
    add = ET.parse(filename)
    for name in ("Beliefs","Modifiers","ModifierArguments","BeliefModifiers"):
        for row in add.findall("./"+name+"/Row"):
            data = {**row.attrib, **{c.tag:c.text for c in row}}
            for key in ("Permanent","RunOnce","Repeatable","NewOnly"):
                if key in data: data[key] = int(data[key]=="true")
            conn.execute(f"INSERT INTO {name} ({','.join(data)}) VALUES ({','.join('?'*len(data))})", list(data.values()))

assert int(manifest.findtext(".//UpdateDatabase/Properties/LoadOrder")) > 30000007
for mode in ("Base", "GS", "Active"):
    if mode == "GS" and not gs.exists(): continue
    c = sqlite3.connect(":memory:")
    db.backup(c)
    c.create_function("Make_Hash",1,lambda s:zlib.crc32(s.encode()))
    if c.execute("SELECT 1 FROM sqlite_master WHERE name='AWIP_Rewards'").fetchone():
        c.executescript("""DROP TABLE AWIP_Rewards;
        DELETE FROM ModifierArguments WHERE ModifierId GLOB 'AWIP_*';
        DELETE FROM ModifierStrings WHERE ModifierId GLOB 'AWIP_*';
        DELETE FROM Modifiers WHERE ModifierId GLOB 'AWIP_*';
        DELETE FROM DynamicModifiers WHERE ModifierType GLOB 'MODIFIER_AWIP_*';
        DELETE FROM Types WHERE Type GLOB 'MODIFIER_AWIP_*';""")
    if mode != "Active":
        for table in ('Beliefs','Modifiers','ModifierArguments','ModifierStrings','BeliefModifiers'):
            c.execute('DELETE FROM '+table)
        load_beliefs(c,game/"Base/Assets/Gameplay/Data/Beliefs.xml")
        if mode == "GS": add_expansion(c)
    c.commit()
    c.execute("PRAGMA foreign_keys=ON")
    base = c.execute("SELECT * FROM BeliefModifiers ORDER BY 1,2").fetchall()
    c.executescript(sql)
    assert c.execute("SELECT * FROM BeliefModifiers ORDER BY 1,2").fetchall() == base
    expected = dict(c.execute("""SELECT b.BeliefType,count(*) FROM Beliefs b
      JOIN BeliefModifiers USING(BeliefType) WHERE BeliefClassType='BELIEF_CLASS_PANTHEON'
      GROUP BY 1"""))
    actual = dict(c.execute("SELECT BeliefType,count(*) FROM AWIP_Rewards GROUP BY 1"))
    if mode == "Base":
        expected["BELIEF_RELIGIOUS_SETTLEMENTS"] += 1
        expected["BELIEF_FERTILITY_RITES"] += 1
    if mode != "Active":
        assert actual == expected, expected.items() ^ actual.items()
        assert len(actual) == (23 if mode == "GS" else 24)
    else:
        assert actual.keys() == expected.keys(), expected.keys() ^ actual.keys()
    assert not c.execute("""SELECT r.* FROM AWIP_Rewards r LEFT JOIN Modifiers m USING(ModifierId)
      LEFT JOIN DynamicModifiers d USING(ModifierType) WHERE d.CollectionType IS NULL
      OR d.CollectionType GLOB 'COLLECTION_ALL_*'""").fetchall()
    grants = list(c.execute("""SELECT BeliefType,a.Value FROM AWIP_Rewards
      JOIN ModifierArguments a USING(ModifierId) WHERE a.Name='UnitType'
      AND BeliefType IN ('BELIEF_RELIGIOUS_SETTLEMENTS','BELIEF_FERTILITY_RITES')"""))
    wanted = [("BELIEF_RELIGIOUS_SETTLEMENTS","UNIT_SETTLER"), ("BELIEF_FERTILITY_RITES","UNIT_BUILDER")]
    if mode=="Active" and "BELIEF_PR_THUNDER" in actual:
        wanted.append(("BELIEF_FERTILITY_RITES","UNIT_PR_TRIBESPERSON"))
        assert c.execute("SELECT 1 FROM AWIP_Rewards WHERE ModifierId='PR_RS_SETTLER_GRANT'").fetchone()
        assert not c.execute("SELECT 1 FROM AWIP_Rewards WHERE ModifierId='PR_FRIT_SET_MARK'").fetchone()
    assert sorted(grants)==sorted(wanted),grants
    assert actual["BELIEF_DANCE_OF_THE_AURORA"] == 2
    print(mode,len(actual),"pantheons,",sum(actual.values()),"effects,",grants)
    c.close()
