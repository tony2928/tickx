import 'package:flutter/material.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/data/db.dart';
import 'package:tickx/services/ticket_media_store.dart';
import 'package:tickx/services/ticket_pdf_service.dart';
import 'package:tickx/widgets/app_notification.dart';
import 'package:tickx/widgets/ticket_list.dart';
import 'package:tickx/widgets/ticket_detail.dart';
import 'package:tickx/widgets/ticket_form.dart';

class Home extends StatefulWidget {
  final bool enableMobileUpload;

  const Home({super.key, this.enableMobileUpload = true});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  RepairTicket? _selectedTicket;
  bool _isEditing = false;
  bool _isCreating = false;
  bool _showArchived = false;
  bool _recientesPrimero = true;
  bool _loading = true;
  String? _loadError;
  bool _formSaving = false;
  bool _ticketBusy = false;

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      await TicketsDatabase.init();
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = 'No se pudieron cargar los tickets: $error';
      });
    }
  }

  void _onTicketSelected(RepairTicket ticket) {
    if (_formSaving) {
      return;
    }
    setState(() {
      _selectedTicket = ticket;
      _isEditing = false;
      _isCreating = false;
    });
  }

  void _startCreating() {
    setState(() {
      _selectedTicket = null;
      _showArchived = false;
      _isCreating = true;
      _isEditing = false;
    });
  }

  Future<bool> _saveTicket(RepairTicket draft) async {
    if (_formSaving) {
      return false;
    }

    final isNew = _isCreating;
    final previous = isNew ? null : _selectedTicket;
    MaterializedImages? materialized;
    var dbCommitted = false;

    setState(() => _formSaving = true);

    try {
      final ticket = draft.copyWith(
        imagePaths: List<String>.from(draft.imagePaths),
      );
      if (isNew) {
        ticket.id = await TicketsDatabase.generateUniqueId();
      }

      materialized = await TicketMediaStore.materialize(
        ticketId: ticket.id,
        imagePaths: draft.imagePaths,
        previousPaths: previous?.imagePaths ?? const [],
      );
      ticket.imagePaths = materialized.paths;

      if (isNew) {
        await TicketsDatabase.addTicket(ticket);
      } else {
        await TicketsDatabase.updateTicket(ticket);
      }
      dbCommitted = true;

      await materialized.cleanupRemovedFiles();

      if (!mounted) {
        return true;
      }
      setState(() {
        _selectedTicket = ticket;
        _isCreating = false;
        _isEditing = false;
        _showArchived = false;
        _formSaving = false;
      });
      return true;
    } catch (error) {
      if (!dbCommitted) {
        await materialized?.rollbackNewCopies();
      }
      if (!mounted) {
        return false;
      }
      AppNotification.show(
        context,
        message: 'No se pudo guardar el ticket: $error',
        type: AppNotificationType.error,
        duration: const Duration(seconds: 5),
      );
      setState(() => _formSaving = false);
      return false;
    }
  }

  void _cancelForm() {
    if (_formSaving) {
      return;
    }
    setState(() {
      _isCreating = false;
      _isEditing = false;
    });
  }

  void _toggleArchivedMode() {
    if (_formSaving) {
      return;
    }
    setState(() {
      _showArchived = !_showArchived;
      _selectedTicket = null;
      _isCreating = false;
      _isEditing = false;
    });
  }

  void _toggleOrden() {
    setState(() {
      _recientesPrimero = !_recientesPrimero;
    });
  }

  Future<void> _changeTicketStatus(RepairStatus newStatus) async {
    final current = _selectedTicket;
    if (current == null || _ticketBusy || current.status == newStatus) {
      return;
    }

    final updated = current.copyWith(status: newStatus);
    setState(() => _ticketBusy = true);
    try {
      await TicketsDatabase.updateTicket(updated);
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedTicket = updated;
        _ticketBusy = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      AppNotification.show(
        context,
        message: 'No se pudo cambiar el estado: $error',
        type: AppNotificationType.error,
        duration: const Duration(seconds: 5),
      );
      setState(() => _ticketBusy = false);
    }
  }

  Future<void> _archiveOrUnarchiveTicket() async {
    final current = _selectedTicket;
    if (current == null || _ticketBusy) {
      return;
    }

    final updated = current.copyWith(isArchived: !current.isArchived);
    setState(() => _ticketBusy = true);
    try {
      await TicketsDatabase.updateTicket(updated);
      if (!mounted) {
        return;
      }
      setState(() {
        _selectedTicket = null;
        _ticketBusy = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      AppNotification.show(
        context,
        message: 'No se pudo archivar o desarchivar el ticket: $error',
        type: AppNotificationType.error,
        duration: const Duration(seconds: 5),
      );
      setState(() => _ticketBusy = false);
    }
  }

  Future<void> _exportSelectedTicketPdf() async {
    if (_selectedTicket == null) {
      return;
    }

    try {
      final path = await TicketPdfService.exportToPdfFile(_selectedTicket!);
      if (!mounted) {
        return;
      }

      if (path == null) {
        AppNotification.show(
          context,
          message: 'Exportación cancelada',
          type: AppNotificationType.warning,
        );
        return;
      }

      AppNotification.show(
        context,
        message: 'PDF guardado en: $path',
        type: AppNotificationType.success,
        duration: const Duration(seconds: 4),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      AppNotification.show(
        context,
        message: 'No se pudo exportar PDF: $e',
        type: AppNotificationType.error,
        duration: const Duration(seconds: 5),
      );
    }
  }

  Future<void> _printSelectedTicket() async {
    if (_selectedTicket == null) {
      return;
    }

    try {
      await TicketPdfService.printTicket(_selectedTicket!);
    } catch (e) {
      if (!mounted) {
        return;
      }
      AppNotification.show(
        context,
        message: 'No se pudo imprimir: $e',
        type: AppNotificationType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text(_loadError!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _loadTickets(showLoading: true),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final baseTickets = _showArchived
        ? TicketsDatabase.archivedTickets
        : TicketsDatabase.activeTickets;
    final ticketsToShow = [...baseTickets]
      ..sort((a, b) {
        final comparison = a.dateReceived.compareTo(b.dateReceived);
        return _recientesPrimero ? -comparison : comparison;
      });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _showArchived
              ? 'TickX - Equipos Archivados'
              : 'TickX - Equipos Activos',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton.icon(
            onPressed: _formSaving ? null : _toggleOrden,
            icon: Icon(_recientesPrimero ? Icons.south : Icons.north),
            label: Text(
              _recientesPrimero ? 'Recientes primero' : 'Antiguos primero',
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: _formSaving ? null : _toggleArchivedMode,
            icon: Icon(_showArchived ? Icons.list_alt : Icons.archive),
            label: Text(_showArchived ? 'Ver Activos' : 'Ver Archivados'),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: FilledButton.icon(
              onPressed: _formSaving ? null : _startCreating,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo Equipo'),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF7FAFF), Color(0xFFEFF4FF)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // Left side: List
              Container(
                width: 360,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AbsorbPointer(
                    absorbing: _formSaving,
                    child: TicketList(
                      tickets: ticketsToShow,
                      selectedTicket: _selectedTicket,
                      onSelect: _onTicketSelected,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              // Right side: Details or Form
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 14,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: _buildRightPanel(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRightPanel() {
    if (_isCreating || _isEditing) {
      return TicketForm(
        ticketToEdit: _isEditing ? _selectedTicket : null,
        enableMobileUpload: widget.enableMobileUpload,
        onSave: _saveTicket,
        onCancel: _cancelForm,
      );
    }

    if (_selectedTicket == null) {
      return Center(
        child: Text(
          _showArchived
              ? 'Selecciona un equipo archivado'
              : 'Selecciona o registra un equipo',
          style: const TextStyle(fontSize: 18, color: Colors.grey),
        ),
      );
    }

    return TicketDetail(
      ticket: _selectedTicket!,
      isBusy: _ticketBusy,
      onEdit: () => setState(() => _isEditing = true),
      onExportPdf: _exportSelectedTicketPdf,
      onPrint: _printSelectedTicket,
      onStatusChange: _changeTicketStatus,
      onArchive: _archiveOrUnarchiveTicket,
    );
  }
}
