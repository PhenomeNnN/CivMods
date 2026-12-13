-- Keep the v3 Real Strategy integration marker independent of wire protocol 5.
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES ('MPG_SYNC_PROTOCOL', '3');
INSERT OR REPLACE INTO GlobalParameters (Name, Value) VALUES ('MPG_CHECKPOINT_PROTOCOL', '5');
