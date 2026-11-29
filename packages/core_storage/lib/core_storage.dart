/// Local-first JSON document storage on SQLite (drift), shared by all apps.
///
/// Apps store small typed models as JSON documents grouped by collection,
/// which avoids per-app codegen while keeping SQLite durability, indexed
/// lookups and a single export format.
library;

export 'src/document_store.dart';
export 'src/open.dart';
