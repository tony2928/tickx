import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/styles.dart';
import 'package:tickx/widgets/ticket_ui.dart';

class TicketList extends StatelessWidget {
  final List<RepairTicket> tickets;
  final RepairTicket? selectedTicket;
  final ValueChanged<RepairTicket> onSelect;
  final int totalCount;
  final bool isArchivedView;
  final TextEditingController? searchController;
  final FocusNode? searchFocusNode;
  final String searchQuery;
  final ValueChanged<String>? onSearchChanged;
  final RepairStatus? statusFilter;
  final ValueChanged<RepairStatus?>? onStatusFilterChanged;
  final Map<RepairStatus, int> statusCounts;
  final VoidCallback? onClearFilters;

  const TicketList({
    super.key,
    required this.tickets,
    this.selectedTicket,
    required this.onSelect,
    this.totalCount = 0,
    this.isArchivedView = false,
    this.searchController,
    this.searchFocusNode,
    this.searchQuery = '',
    this.onSearchChanged,
    this.statusFilter,
    this.onStatusFilterChanged,
    this.statusCounts = const <RepairStatus, int>{},
    this.onClearFilters,
  });

  static final DateFormat _dateFormat = DateFormat('dd/MM/yyyy · HH:mm');

  @override
  Widget build(BuildContext context) {
    final effectiveTotal = totalCount > 0 ? totalCount : tickets.length;
    final hasActiveFilters =
        searchQuery.trim().isNotEmpty || statusFilter != null;
    final todosCount = statusCounts.isNotEmpty
        ? statusCounts.values.fold<int>(0, (sum, count) => sum + count)
        : effectiveTotal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onSearchChanged != null || onStatusFilterChanged != null)
          _SidebarControls(
            searchController: searchController,
            searchFocusNode: searchFocusNode,
            searchQuery: searchQuery,
            onSearchChanged: onSearchChanged,
            statusFilter: statusFilter,
            onStatusFilterChanged: onStatusFilterChanged,
            statusCounts: statusCounts,
            todosCount: todosCount,
            visibleCount: tickets.length,
            totalCount: effectiveTotal,
            isArchivedView: isArchivedView,
            hasActiveFilters: hasActiveFilters,
            onClearFilters: onClearFilters,
          ),
        Expanded(
          child: tickets.isEmpty
              ? _buildEmptyState(
                  hasActiveFilters: hasActiveFilters,
                  hasAnyTickets: effectiveTotal > 0,
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  itemCount: tickets.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.xs),
                  itemBuilder: (context, index) {
                    final item = tickets[index];
                    final isSelected = item.id == selectedTicket?.id;
                    return _TicketListCard(
                      ticket: item,
                      isSelected: isSelected,
                      formattedDate: _dateFormat.format(item.dateReceived),
                      onTap: () => onSelect(item),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyState({
    required bool hasActiveFilters,
    required bool hasAnyTickets,
  }) {
    if (hasAnyTickets || hasActiveFilters) {
      return EmptyStateView(
        icon: Icons.filter_alt_off_rounded,
        title: 'Sin coincidencias',
        subtitle:
            'No se encontraron equipos que coincidan con la búsqueda o el estado seleccionado.',
        actionLabel: onClearFilters != null ? 'Limpiar filtros' : null,
        actionIcon: Icons.clear_all_rounded,
        onAction: onClearFilters,
        accentColor: AppColors.inkSecondary,
        accentBackground: AppColors.canvasSubtle,
        accentBorderColor: AppColors.border,
        padding: const EdgeInsets.all(AppSpacing.lg),
      );
    }

    return EmptyStateView(
      icon: isArchivedView
          ? Icons.inventory_2_outlined
          : Icons.devices_other_rounded,
      title: isArchivedView
          ? 'No hay equipos archivados'
          : 'Sin equipos registrados',
      subtitle: isArchivedView
          ? 'Los equipos que archives aparecerán aquí para consulta.'
          : 'Registra el primer equipo con "Nuevo Equipo" para iniciar.',
      accentColor: AppColors.inkSecondary,
      accentBackground: AppColors.canvasSubtle,
      accentBorderColor: AppColors.border,
      padding: const EdgeInsets.all(AppSpacing.lg),
    );
  }
}

class _SidebarControls extends StatelessWidget {
  final TextEditingController? searchController;
  final FocusNode? searchFocusNode;
  final String searchQuery;
  final ValueChanged<String>? onSearchChanged;
  final RepairStatus? statusFilter;
  final ValueChanged<RepairStatus?>? onStatusFilterChanged;
  final Map<RepairStatus, int> statusCounts;
  final int todosCount;
  final int visibleCount;
  final int totalCount;
  final bool isArchivedView;
  final bool hasActiveFilters;
  final VoidCallback? onClearFilters;

  const _SidebarControls({
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.statusFilter,
    required this.onStatusFilterChanged,
    required this.statusCounts,
    required this.todosCount,
    required this.visibleCount,
    required this.totalCount,
    required this.isArchivedView,
    required this.hasActiveFilters,
    required this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    final countLabel = hasActiveFilters
        ? '$visibleCount de $totalCount ${totalCount == 1 ? 'equipo' : 'equipos'}'
        : '$visibleCount ${visibleCount == 1 ? (isArchivedView ? 'equipo archivado' : 'equipo activo') : (isArchivedView ? 'equipos archivados' : 'equipos activos')}';

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onSearchChanged != null) ...[
                  TextField(
                    key: const ValueKey('ticket-list-search'),
                    controller: searchController,
                    focusNode: searchFocusNode,
                    onChanged: onSearchChanged,
                    textInputAction: TextInputAction.search,
                    style: AppTypography.tabularBody.copyWith(fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.surfaceMuted,
                      hintText: 'Buscar cliente, modelo, folio o teléfono...',
                      hintStyle: const TextStyle(
                        color: AppColors.inkSubtle,
                        fontSize: 12.5,
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 38,
                        minHeight: 38,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      suffixIcon: searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Limpiar búsqueda',
                              icon: const Icon(Icons.close_rounded, size: 17),
                              onPressed: () {
                                searchController?.clear();
                                onSearchChanged?.call('');
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (onStatusFilterChanged != null)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _StatusFilterChip(
                        chipKey: const ValueKey('status-filter-all'),
                        label: 'Todos',
                        count: todosCount,
                        selected: statusFilter == null,
                        onSelected: () => onStatusFilterChanged?.call(null),
                      ),
                      for (final status in RepairStatus.values)
                        _StatusFilterChip(
                          chipKey: ValueKey('status-filter-${status.name}'),
                          label: statusLabel(status),
                          count: statusCounts[status] ?? 0,
                          selected: statusFilter == status,
                          status: status,
                          onSelected: () => onStatusFilterChanged?.call(
                            statusFilter == status ? null : status,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 7,
            ),
            decoration: const BoxDecoration(
              color: AppColors.surfaceMuted,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    countLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.tabularMeta.copyWith(fontSize: 12),
                  ),
                ),
                if (hasActiveFilters && onClearFilters != null)
                  InkWell(
                    borderRadius: AppRadii.xsBorder,
                    onTap: onClearFilters,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        'Limpiar',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  final Key chipKey;
  final String label;
  final int count;
  final bool selected;
  final RepairStatus? status;
  final VoidCallback onSelected;

  const _StatusFilterChip({
    required this.chipKey,
    required this.label,
    required this.count,
    required this.selected,
    this.status,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final style = status != null ? statusStyleFor(status!) : null;
    final background = selected
        ? (style?.background ?? AppColors.primarySoft)
        : AppColors.surfaceMuted;
    final borderColor = selected
        ? (style?.border ?? AppColors.primaryBorder)
        : AppColors.border;
    final foreground = selected
        ? (style?.foreground ?? AppColors.primaryInk)
        : AppColors.inkSecondary;

    return FilterChip(
      key: chipKey,
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onSelected(),
      backgroundColor: background,
      selectedColor: background,
      side: BorderSide(color: borderColor),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (style != null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: style.dot,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: foreground,
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: selected
                  ? Colors.white.withValues(alpha: 0.8)
                  : AppColors.canvasSubtle,
              borderRadius: AppRadii.pillBorder,
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: selected ? foreground : AppColors.inkMuted,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TicketListCard extends StatelessWidget {
  final RepairTicket ticket;
  final bool isSelected;
  final String formattedDate;
  final VoidCallback onTap;

  const _TicketListCard({
    required this.ticket,
    required this.isSelected,
    required this.formattedDate,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final modelText = ticket.deviceModel.trim().isNotEmpty
        ? ticket.deviceModel
        : deviceTypeLabel(ticket.deviceType);

    return SurfaceCard(
      padding: AppSpacing.compactCardPadding,
      backgroundColor: isSelected
          ? AppColors.surfaceSelected
          : AppColors.surface,
      borderColor: isSelected ? AppColors.primaryBorder : AppColors.border,
      borderWidth: isSelected ? 1.5 : 1.0,
      borderRadius: AppRadii.lg,
      shadows: AppShadows.none,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              DeviceAvatar(
                deviceType: ticket.deviceType,
                size: 36,
                selected: isSelected,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ticket.customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.inkPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        StatusBadge(status: ticket.status, compact: true),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      modelText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.inkSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  ticket.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.ticketId.copyWith(
                    fontSize: 11.5,
                    color: isSelected
                        ? AppColors.primaryInk
                        : AppColors.inkMuted,
                  ),
                ),
              ),
              if (ticket.imagePaths.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.85)
                        : AppColors.canvasSubtle,
                    borderRadius: AppRadii.pillBorder,
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primaryBorder
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.photo_camera_outlined,
                        size: 12,
                        color: AppColors.inkSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${ticket.imagePaths.length}',
                        style: AppTypography.tabularMeta.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 13,
                color: AppColors.inkSubtle,
              ),
              const SizedBox(width: 4),
              Text(
                formattedDate,
                style: AppTypography.tabularMeta.copyWith(fontSize: 11.5),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Recibe: ${ticket.receivedBy}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTypography.tabularMeta.copyWith(fontSize: 11.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
