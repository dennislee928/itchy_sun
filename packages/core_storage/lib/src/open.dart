import 'package:drift_flutter/drift_flutter.dart';

import 'document_store.dart';

/// Opens (or creates) the app's on-device database in the app documents dir.
DocumentStore openDocumentStore(String name) =>
    DocumentStore(driftDatabase(name: name));
