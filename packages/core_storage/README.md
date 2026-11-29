# core_storage

A local-first JSON document store on SQLite (drift) that needs no codegen. It provides `put`, `get`, `list`, `delete`, `watch` and `exportAll`/`importAll` for backups.
Use `openDocumentStore("capture")` in apps and `DocumentStore(NativeDatabase.memory())` in tests.
