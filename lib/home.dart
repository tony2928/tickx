import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tickx/data/db.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/services/ticket_media_store.dart';
import 'package:tickx/services/ticket_pdf_service.dart';
import 'package:tickx/styles.dart';
import 'package:tickx/widgets/app_notification.dart';
import 'package:tickx/widgets/ticket_detail.dart';
import 'package:tickx/widgets/ticket_form.dart';
import 'package:tickx/widgets/ticket_list.dart';
import 'package:tickx/widgets/ticket_ui.dart';

class Home extends StatefulWidget {
  final bool enableMobileUpload;

  const Home({super.key, this.enableMobileUpload = true});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  RepairTicket? _selectedTicket;
  bool _isEditing = false;
  bool _isCreating = false;
  bool _showArchived = false;
  bool _recientesPrimero = true;
  bool _loading = true;
  String? _loadError;
  bool _formSaving = false;
  bool _ticketBusy = false;
  String _searchQuery = '';
  RepairStatus? _statusFilter;

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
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
    if (_formSaving) {
      return;
    }
    _searchController.clear();
    setState(() {
      _selectedTicket = null;
      _showArchived = false;
      _searchQuery = '';
      _statusFilter = null;
      _isCreating = true;
      _isEditing = false;
    });
  }

  void _focusSearchField() {
    if (_formSaving) {
      return;
    }
    _searchFocusNode.requestFocus();
    if (_searchController.text.isNotEmpty) {
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _searchController.text.length,
      );
    }
  }

  void _onSearchChanged(String value) {
    if (_searchQuery == value) {
      return;
    }
    setState(() {
      _searchQuery = value;
    });
  }

  void _onStatusFilterChanged(RepairStatus? status) {
    if (_statusFilter == status) {
      return;
    }
    setState(() {
      _statusFilter = status;
    });
  }

  void _clearSearch() {
    _searchController.clear();
    if (_searchQuery.isEmpty) {
      return;
    }
    setState(() {
      _searchQuery = '';
    });
  }

  void _clearFilters() {
    _searchController.clear();
    if (_searchQuery.isEmpty && _statusFilter == null) {
      return;
    }
    setState(() {
      _searchQuery = '';
      _statusFilter = null;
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
      if (isNew) {
        _searchController.clear();
      }
      setState(() {
        _selectedTicket = ticket;
        _isCreating = false;
        _isEditing = false;
        _showArchived = false;
        if (isNew) {
          _searchQuery = '';
          _statusFilter = null;
        }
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
    _searchController.clear();
    setState(() {
      _showArchived = !_showArchived;
      _selectedTicket = null;
      _isCreating = false;
      _isEditing = false;
      _searchQuery = '';
      _statusFilter = null;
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

  bool _matchesSearch(RepairTicket ticket, String normalizedQuery) {
    if (normalizedQuery.isEmpty) {
      return true;
    }
    return ticket.customerName.toLowerCase().contains(normalizedQuery) ||
        ticket.deviceModel.toLowerCase().contains(normalizedQuery) ||
        ticket.id.toLowerCase().contains(normalizedQuery) ||
        ticket.phoneNumber.toLowerCase().contains(normalizedQuery) ||
        ticket.receivedBy.toLowerCase().contains(normalizedQuery) ||
        ticket.customerReportedIssue.toLowerCase().contains(normalizedQuery);
  }

  Map<RepairStatus, int> _buildStatusCounts(List<RepairTicket> tickets) {
    final counts = <RepairStatus, int>{
      for (final status in RepairStatus.values) status: 0,
    };
    for (final ticket in tickets) {
      counts[ticket.status] = (counts[ticket.status] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.canvas,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: SurfaceCard(
              padding: AppSpacing.panelPadding,
              shadows: AppShadows.none,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: AppRadii.lgBorder,
                    ),
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Cargando equipos...',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Abriendo la base de datos local de TickX',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        backgroundColor: AppColors.canvas,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SurfaceCard(
              padding: AppSpacing.panelPadding,
              shadows: AppShadows.none,
              child: EmptyStateView(
                icon: Icons.error_outline_rounded,
                title: 'No se pudo abrir la base de datos',
                subtitle: _loadError!,
                actionLabel: 'Reintentar',
                actionIcon: Icons.refresh_rounded,
                onAction: () => _loadTickets(showLoading: true),
                accentColor: AppColors.danger,
                accentBackground: AppColors.dangerSoft,
                accentBorderColor: AppColors.dangerBorder,
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      );
    }

    final activeTickets = TicketsDatabase.activeTickets;
    final archivedTickets = TicketsDatabase.archivedTickets;
    final baseTickets = _showArchived ? archivedTickets : activeTickets;
    final normalizedQuery = _searchQuery.trim().toLowerCase();
    final searchMatches = baseTickets
        .where((ticket) => _matchesSearch(ticket, normalizedQuery))
        .toList();
    final statusCounts = _buildStatusCounts(searchMatches);

    final filteredTickets = _statusFilter == null
        ? searchMatches
        : searchMatches
              .where((ticket) => ticket.status == _statusFilter)
              .toList();

    final ticketsToShow = [...filteredTickets]
      ..sort((a, b) {
        final comparison = a.dateReceived.compareTo(b.dateReceived);
        return _recientesPrimero ? -comparison : comparison;
      });

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
          if (!_formSaving) {
            _startCreating();
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          if (!_formSaving && !_isCreating && !_isEditing) {
            _focusSearchField();
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_formSaving) {
            return;
          }
          if (_isCreating || _isEditing) {
            _cancelForm();
          } else if (_searchQuery.isNotEmpty) {
            _clearSearch();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: AppColors.canvas,
          body: SafeArea(
            child: Column(
              children: [
                _WorkspaceHeader(
                  showArchived: _showArchived,
                  recientesPrimero: _recientesPrimero,
                  activeCount: activeTickets.length,
                  archivedCount: archivedTickets.length,
                  formSaving: _formSaving,
                  onToggleSort: _toggleOrden,
                  onToggleArchived: _toggleArchivedMode,
                  onNewTicket: _startCreating,
                ),
                Expanded(
                  child: Padding(
                    padding: AppSpacing.shellPadding,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 368,
                          child: SurfaceCard(
                            padding: EdgeInsets.zero,
                            backgroundColor: AppColors.surface,
                            borderColor: AppColors.border,
                            borderRadius: AppRadii.xl,
                            shadows: AppShadows.none,
                            child: AbsorbPointer(
                              absorbing: _formSaving,
                              child: TicketList(
                                tickets: ticketsToShow,
                                totalCount: baseTickets.length,
                                isArchivedView: _showArchived,
                                selectedTicket: _selectedTicket,
                                onSelect: _onTicketSelected,
                                searchController: _searchController,
                                searchFocusNode: _searchFocusNode,
                                searchQuery: _searchQuery,
                                onSearchChanged: _onSearchChanged,
                                statusFilter: _statusFilter,
                                onStatusFilterChanged: _onStatusFilterChanged,
                                statusCounts: statusCounts,
                                onClearFilters: _clearFilters,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.paneGap),
                        Expanded(
                          child: SurfaceCard(
                            padding: EdgeInsets.zero,
                            backgroundColor: AppColors.surface,
                            borderColor: AppColors.border,
                            borderRadius: AppRadii.xl,
                            shadows: AppShadows.none,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              child: _buildRightPanel(
                                activeTickets: activeTickets,
                                archivedCount: archivedTickets.length,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRightPanel({
    required List<RepairTicket> activeTickets,
    required int archivedCount,
  }) {
    if (_isCreating || _isEditing) {
      return TicketForm(
        key: ValueKey(
          'ticket-form-${_isEditing ? _selectedTicket?.id : 'new'}',
        ),
        ticketToEdit: _isEditing ? _selectedTicket : null,
        enableMobileUpload: widget.enableMobileUpload,
        onSave: _saveTicket,
        onCancel: _cancelForm,
      );
    }

    if (_selectedTicket == null) {
      return KeyedSubtree(
        key: ValueKey('empty-workspace-$_showArchived'),
        child: _buildEmptyWorkspace(
          activeTickets: activeTickets,
          archivedCount: archivedCount,
        ),
      );
    }

    return TicketDetail(
      key: ValueKey('ticket-detail-${_selectedTicket!.id}'),
      ticket: _selectedTicket!,
      isBusy: _ticketBusy,
      onEdit: () => setState(() => _isEditing = true),
      onExportPdf: _exportSelectedTicketPdf,
      onPrint: _printSelectedTicket,
      onStatusChange: _changeTicketStatus,
      onArchive: _archiveOrUnarchiveTicket,
    );
  }

  Widget _buildEmptyWorkspace({
    required List<RepairTicket> activeTickets,
    required int archivedCount,
  }) {
    final activeCount = activeTickets.length;
    final readyCount = activeTickets
        .where((ticket) => ticket.status == RepairStatus.ready)
        .length;

    final activeSubtitle = activeCount == 0
        ? 'Aún no hay equipos activos en taller. Registra el primer equipo para iniciar el seguimiento.'
        : 'Tienes $activeCount ${activeCount == 1 ? 'equipo activo' : 'equipos activos'} ($readyCount ${readyCount == 1 ? 'listo' : 'listos'} para entregar). Elige uno en la lista lateral o registra uno nuevo.';

    final archivedSubtitle = archivedCount == 0
        ? 'No hay equipos archivados por el momento.'
        : 'Consulta $archivedCount ${archivedCount == 1 ? 'equipo archivado' : 'equipos archivados'} desde la lista lateral para ver su detalle o devolverlo a activos.';

    final activeCountsByStatus = _buildStatusCounts(activeTickets);

    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.panelPadding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              EmptyStateView(
                icon: _showArchived
                    ? Icons.inventory_2_outlined
                    : Icons.handyman_rounded,
                title: _showArchived
                    ? 'Selecciona un equipo archivado'
                    : 'Selecciona o registra un equipo',
                subtitle: _showArchived ? archivedSubtitle : activeSubtitle,
                actionLabel: _showArchived ? null : 'Nuevo Equipo',
                actionIcon: Icons.add_rounded,
                onAction: _showArchived || _formSaving ? null : _startCreating,
                accentColor: _showArchived
                    ? AppColors.inkSecondary
                    : AppColors.primary,
                accentBackground: _showArchived
                    ? AppColors.canvasSubtle
                    : AppColors.primarySoft,
                accentBorderColor: _showArchived
                    ? AppColors.border
                    : AppColors.primaryBorder,
                padding: EdgeInsets.zero,
              ),
              if (!_showArchived && activeCount > 0) ...[
                const SizedBox(height: AppSpacing.xl),
                SurfaceCard(
                  padding: AppSpacing.cardPadding,
                  backgroundColor: AppColors.surfaceMuted,
                  borderColor: AppColors.border,
                  shadows: AppShadows.none,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader(
                        icon: Icons.analytics_outlined,
                        title: 'Resumen en taller',
                        subtitle: 'Haz clic en un estado para filtrar la lista',
                      ),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final status in RepairStatus.values)
                            if ((activeCountsByStatus[status] ?? 0) > 0)
                              _SummaryStatusPill(
                                status: status,
                                count: activeCountsByStatus[status]!,
                                onTap: () => _onStatusFilterChanged(status),
                              ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Atajos: Ctrl+N nuevo equipo · Ctrl+F buscar · Esc limpiar o cancelar',
                textAlign: TextAlign.center,
                style: AppTypography.tabularMeta.copyWith(
                  fontSize: 12,
                  color: AppColors.inkSubtle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkspaceHeader extends StatelessWidget {
  final bool showArchived;
  final bool recientesPrimero;
  final int activeCount;
  final int archivedCount;
  final bool formSaving;
  final VoidCallback onToggleSort;
  final VoidCallback onToggleArchived;
  final VoidCallback onNewTicket;

  const _WorkspaceHeader({
    required this.showArchived,
    required this.recientesPrimero,
    required this.activeCount,
    required this.archivedCount,
    required this.formSaving,
    required this.onToggleSort,
    required this.onToggleArchived,
    required this.onNewTicket,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 11,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: AppRadii.mdBorder,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.handyman_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  showArchived
                      ? 'TickX - Equipos Archivados'
                      : 'TickX - Equipos Activos',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkPrimary,
                  ),
                ),
                Text(
                  showArchived
                      ? 'Historial de equipos archivados'
                      : 'Papelería y taller · Control de reparaciones',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Tooltip(
            message: 'Ordenar por fecha de recepción',
            child: OutlinedButton.icon(
              onPressed: formSaving ? null : onToggleSort,
              icon: Icon(
                recientesPrimero ? Icons.south_rounded : Icons.north_rounded,
                size: 17,
              ),
              label: Text(
                recientesPrimero ? 'Recientes primero' : 'Antiguos primero',
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          OutlinedButton.icon(
            onPressed: formSaving ? null : onToggleArchived,
            icon: Icon(
              showArchived ? Icons.list_alt_rounded : Icons.archive_outlined,
              size: 17,
            ),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(showArchived ? 'Ver Activos' : 'Ver Archivados'),
                const SizedBox(width: 6),
                _HeaderCountPill(
                  count: showArchived ? activeCount : archivedCount,
                  highlighted: showArchived,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Tooltip(
            message: 'Registrar equipo (Ctrl+N)',
            child: FilledButton.icon(
              onPressed: formSaving ? null : onNewTicket,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nuevo Equipo'),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCountPill extends StatelessWidget {
  final int count;
  final bool highlighted;

  const _HeaderCountPill({required this.count, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.primarySoft : AppColors.canvasSubtle,
        borderRadius: AppRadii.pillBorder,
        border: Border.all(
          color: highlighted ? AppColors.primaryBorder : AppColors.border,
        ),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: highlighted ? AppColors.primaryInk : AppColors.inkSecondary,
          fontFeatures: AppTypography.tabularFigures,
        ),
      ),
    );
  }
}

class _SummaryStatusPill extends StatelessWidget {
  final RepairStatus status;
  final int count;
  final VoidCallback onTap;

  const _SummaryStatusPill({
    required this.status,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: AppRadii.pillBorder,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.pillBorder,
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusBadge(status: status, compact: true),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: AppTypography.tabularMeta.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.inkPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
