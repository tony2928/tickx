import 'package:path/path.dart' as p;
import 'package:sembast/sembast_io.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/services/app_storage.dart';

class TicketsDatabase {
  static final List<RepairTicket> _tickets = [];
  static Database? _database;
  static Future<void>? _initializing;
  static final StoreRef<String, Map<String, dynamic>> _store =
      stringMapStoreFactory.store('tickets');

  static Future<void> init() {
    if (_database != null) {
      return Future.value();
    }
    return _initializing ??= _initialize().whenComplete(() {
      _initializing = null;
    });
  }

  static Future<void> _initialize() async {
    final dataDirectory = await AppStorage.dataDirectory();
    final dbPath = p.join(dataDirectory.path, 'tickx.db');
    Database? database;

    try {
      database = await databaseFactoryIo.openDatabase(dbPath);
      final records = await _store.find(database);
      final loaded = records
          .map((record) => RepairTicket.fromMap(record.value))
          .toList();
      _tickets
        ..clear()
        ..addAll(loaded);
      _database = database;
    } catch (_) {
      if (database != null) {
        await database.close();
      }
      _database = null;
      rethrow;
    }
  }

  static List<RepairTicket> get activeTickets =>
      _tickets.where((t) => !t.isArchived).toList();
  static List<RepairTicket> get archivedTickets =>
      _tickets.where((t) => t.isArchived).toList();

  static Future<String> generateUniqueId() async {
    await init();
    String candidate;
    do {
      candidate = RepairTicket.generateId();
    } while (_tickets.any((ticket) => ticket.id == candidate));
    return candidate;
  }

  /// Agrega un ticket. Si su ID está vacío o ya existe, asigna uno nuevo y
  /// devuelve el ticket guardado con el ID definitivo.
  static Future<RepairTicket> addTicket(RepairTicket ticket) async {
    await init();
    var candidateId = ticket.id.trim();
    if (candidateId.isEmpty || _tickets.any((t) => t.id == candidateId)) {
      candidateId = await generateUniqueId();
    }
    ticket.id = candidateId;
    await _store.record(ticket.id).put(_database!, ticket.toMap());
    _tickets.insert(0, ticket);
    return ticket;
  }

  static Future<void> updateTicket(RepairTicket ticket) async {
    await init();
    final index = _tickets.indexWhere((t) => t.id == ticket.id);
    if (index == -1) {
      throw StateError('El ticket ${ticket.id} no existe.');
    }
    await _store.record(ticket.id).put(_database!, ticket.toMap());
    _tickets[index] = ticket;
  }

  static Future<void> setArchived(String id, bool isArchived) async {
    await init();
    final index = _tickets.indexWhere((t) => t.id == id);
    if (index == -1) {
      throw StateError('El ticket $id no existe.');
    }
    final updated = _tickets[index].copyWith(isArchived: isArchived);
    await _store.record(id).put(_database!, updated.toMap());
    _tickets[index] = updated;
  }

  static Future<void> archiveTicket(String id) => setArchived(id, true);

  static Future<void> deleteTicket(String id) async {
    await init();
    await _store.record(id).delete(_database!);
    _tickets.removeWhere((t) => t.id == id);
  }

  /// Cierra la base y limpia el estado estático entre pruebas.
  static Future<void> resetForTesting() async {
    try {
      await _initializing;
    } catch (_) {
      // Una inicialización fallida no debe impedir la limpieza.
    }
    await _database?.close();
    _database = null;
    _initializing = null;
    _tickets.clear();
  }
}
