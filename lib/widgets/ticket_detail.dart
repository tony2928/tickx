import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:tickx/models/ticket.dart';
import 'package:tickx/styles.dart';
import 'package:tickx/widgets/app_notification.dart';
import 'package:tickx/widgets/photo_lightbox.dart';
import 'package:tickx/widgets/ticket_ui.dart';

class TicketDetail extends StatelessWidget {
  final RepairTicket ticket;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onExportPdf;
  final VoidCallback onPrint;
  final Function(RepairStatus) onStatusChange;
  final VoidCallback onArchive;

  const TicketDetail({
    super.key,
    required this.ticket,
    this.isBusy = false,
    required this.onEdit,
    required this.onExportPdf,
    required this.onPrint,
    required this.onStatusChange,
    required this.onArchive,
  });

  Future<void> _copyToClipboard(
    BuildContext context, {
    required String value,
    required String notificationMessage,
  }) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) {
      return;
    }
    AppNotification.show(
      context,
      message: notificationMessage,
      type: AppNotificationType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd/MM/yyyy · HH:mm');
    final formattedDate = dateFmt.format(ticket.dateReceived);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeroHeaderCard(context, formattedDate),
              const SizedBox(height: AppSpacing.sm),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 700;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildResponsivePair(
                        isWide: isWide,
                        first: _CustomerReceptionCard(
                          ticket: ticket,
                          formattedDate: formattedDate,
                          onCopyPhone: () => _copyToClipboard(
                            context,
                            value: ticket.phoneNumber,
                            notificationMessage:
                                'Teléfono copiado: ${ticket.phoneNumber}',
                          ),
                        ),
                        second: _DeviceConditionCard(ticket: ticket),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _buildResponsivePair(
                        isWide: isWide,
                        first: _NarrativeCard(
                          title: 'Problema Reportado (Cliente)',
                          content: ticket.customerReportedIssue,
                          emptyPlaceholder: 'Sin problema reportado registrado',
                          icon: Icons.assignment_late_outlined,
                          accentColor: AppColors.info,
                          headerTint: AppColors.infoSoft,
                          borderColor: AppColors.infoBorder,
                          iconColor: AppColors.info,
                        ),
                        second: _NarrativeCard(
                          title: 'Diagnóstico Técnico',
                          content: ticket.technicianAssessment,
                          emptyPlaceholder:
                              'Sin diagnóstico técnico registrado',
                          icon: Icons.engineering_outlined,
                          accentColor: AppColors.success,
                          headerTint: AppColors.successSoft,
                          borderColor: AppColors.successBorder,
                          iconColor: AppColors.success,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              _buildPhotosCard(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResponsivePair({
    required bool isWide,
    required Widget first,
    required Widget second,
  }) {
    if (isWide) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: first),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: second),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        first,
        const SizedBox(height: AppSpacing.md),
        second,
      ],
    );
  }

  Widget _buildHeroHeaderCard(BuildContext context, String formattedDate) {
    final textTheme = Theme.of(context).textTheme;
    final modelText = ticket.deviceModel.trim().isEmpty
        ? 'Modelo sin especificar'
        : ticket.deviceModel;

    return SurfaceCard(
      padding: AppSpacing.cardPadding,
      shadows: AppShadows.card,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWideHeader = constraints.maxWidth >= 680;
          final statusSelector = _StatusSelectorMenu(
            status: ticket.status,
            isBusy: isBusy,
            onStatusChange: onStatusChange,
          );

          final identityHeader = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DeviceAvatar(deviceType: ticket.deviceType, size: 48),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: SelectableText(
                            ticket.customerName,
                            style: textTheme.headlineSmall?.copyWith(
                              color: AppColors.inkPrimary,
                            ),
                          ),
                        ),
                        if (ticket.isArchived) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.neutralSoft,
                              borderRadius: AppRadii.pillBorder,
                              border: Border.all(
                                color: AppColors.neutralBorder,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.inventory_2_outlined,
                                  size: 12,
                                  color: AppColors.neutralInk,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Archivado',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.neutralInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _CopyableTicketIdChip(
                          ticketId: ticket.id,
                          onTap: () => _copyToClipboard(
                            context,
                            value: ticket.id,
                            notificationMessage: 'Folio copiado: ${ticket.id}',
                          ),
                        ),
                        DeviceBadge(
                          deviceType: ticket.deviceType,
                          fullLabel: true,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: AppRadii.smBorder,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            modelText,
                            style: textTheme.labelMedium?.copyWith(
                              color: AppColors.inkPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (isWideHeader) ...[
                const SizedBox(width: AppSpacing.md),
                statusSelector,
              ],
            ],
          );

          final metadataRow = Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _InlineMetaItem(
                icon: Icons.schedule_rounded,
                text: 'Recibido: $formattedDate',
              ),
              _InlineMetaItem(
                icon: Icons.badge_outlined,
                text: 'Recibido por: ${ticket.receivedBy}',
              ),
            ],
          );

          final actionsWrap = Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _DetailActionButton(
                label: 'Editar',
                tooltip: 'Editar',
                icon: Icons.edit_outlined,
                onPressed: isBusy ? null : onEdit,
                tone: _ActionTone.primary,
              ),
              _DetailActionButton(
                label: 'Exportar PDF',
                tooltip: 'Exportar PDF',
                icon: Icons.picture_as_pdf_outlined,
                onPressed: onExportPdf,
              ),
              _DetailActionButton(
                label: 'Imprimir',
                tooltip: 'Imprimir',
                icon: Icons.print_outlined,
                onPressed: onPrint,
              ),
              _DetailActionButton(
                label: ticket.isArchived ? 'Desarchivar' : 'Archivar',
                tooltip: ticket.isArchived ? 'Desarchivar' : 'Archivar',
                icon: ticket.isArchived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
                onPressed: isBusy ? null : onArchive,
                tone: ticket.isArchived
                    ? _ActionTone.neutral
                    : _ActionTone.danger,
              ),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              identityHeader,
              if (!isWideHeader) ...[
                const SizedBox(height: AppSpacing.sm),
                Align(alignment: Alignment.centerLeft, child: statusSelector),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xs,
                children: [metadataRow, actionsWrap],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Divider(),
              ),
              _RepairStatusPipeline(
                currentStatus: ticket.status,
                isBusy: isBusy,
                onStatusSelected: onStatusChange,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPhotosCard(BuildContext context) {
    final total = ticket.imagePaths.length;

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            icon: Icons.photo_library_outlined,
            title: 'Fotos del equipo',
            subtitle: total == 0
                ? 'No hay fotografías adjuntas en este registro'
                : 'Haz clic sobre cualquier fotografía para ampliarla',
            trailing: total == 0
                ? null
                : Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: AppRadii.pillBorder,
                      border: Border.all(color: AppColors.primaryBorder),
                    ),
                    child: Text(
                      total == 1 ? '1 foto' : '$total fotos',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryInk,
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                  ),
          ),
          if (total == 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xl,
              ),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: AppRadii.mdBorder,
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadii.mdBorder,
                      border: Border.all(color: AppColors.border),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.photo_library_outlined,
                      size: 22,
                      color: AppColors.inkSubtle,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    'Sin imágenes adjuntas',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Puedes agregar fotografías editando este equipo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
                  ),
                ],
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: total,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 230,
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                childAspectRatio: 1.12,
              ),
              itemBuilder: (context, index) {
                return _PhotoGalleryTile(
                  imagePath: ticket.imagePaths[index],
                  index: index,
                  total: total,
                  onTap: () => PhotoLightbox.show(
                    context,
                    imagePaths: ticket.imagePaths,
                    initialIndex: index,
                    title: 'Ticket: ${ticket.id} · ${ticket.customerName}',
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _CopyableTicketIdChip extends StatelessWidget {
  final String ticketId;
  final VoidCallback onTap;

  const _CopyableTicketIdChip({required this.ticketId, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Copiar folio',
      child: Material(
        color: AppColors.surfaceMuted,
        borderRadius: AppRadii.smBorder,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadii.smBorder,
          hoverColor: AppColors.surfaceHover,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: AppRadii.smBorder,
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Ticket: $ticketId', style: AppTypography.ticketId),
                const SizedBox(width: 6),
                const Icon(
                  Icons.content_copy_rounded,
                  size: 13,
                  color: AppColors.inkMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineMetaItem extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InlineMetaItem({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.inkMuted),
        const SizedBox(width: 6),
        Text(text, style: AppTypography.tabularMeta),
      ],
    );
  }
}

enum _ActionTone { neutral, primary, danger }

class _DetailActionButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final _ActionTone tone;

  const _DetailActionButton({
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.tone = _ActionTone.neutral,
  });

  @override
  Widget build(BuildContext context) {
    final Color fg;
    final Color bg;
    final Color border;

    switch (tone) {
      case _ActionTone.primary:
        fg = AppColors.primaryInk;
        bg = AppColors.primarySoft;
        border = AppColors.primaryBorder;
      case _ActionTone.danger:
        fg = AppColors.danger;
        bg = AppColors.surface;
        border = AppColors.dangerBorder;
      case _ActionTone.neutral:
        fg = AppColors.inkPrimary;
        bg = AppColors.surface;
        border = AppColors.borderStrong;
    }

    return Tooltip(
      message: tooltip,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          backgroundColor: bg,
          disabledForegroundColor: AppColors.inkSubtle,
          side: BorderSide(
            color: onPressed == null ? AppColors.border : border,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          minimumSize: const Size(0, 36),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.smBorder),
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        icon: Icon(icon, size: 16),
        label: Text(label),
      ),
    );
  }
}

class _StatusSelectorMenu extends StatelessWidget {
  final RepairStatus status;
  final bool isBusy;
  final Function(RepairStatus) onStatusChange;

  const _StatusSelectorMenu({
    required this.status,
    required this.isBusy,
    required this.onStatusChange,
  });

  @override
  Widget build(BuildContext context) {
    final style = statusStyleFor(status);
    final label = statusLabel(status);

    return Tooltip(
      message: 'Cambiar estado de reparación',
      child: PopupMenuButton<RepairStatus>(
        enabled: !isBusy,
        initialValue: status,
        tooltip: '',
        offset: const Offset(0, 42),
        onSelected: (next) {
          if (next != status) {
            onStatusChange(next);
          }
        },
        itemBuilder: (context) => RepairStatus.values.map((item) {
          final isCurrent = item == status;
          return PopupMenuItem<RepairStatus>(
            value: item,
            child: Row(
              children: [
                StatusBadge(status: item, compact: true, showIcon: true),
                const Spacer(),
                if (isCurrent) ...[
                  const SizedBox(width: AppSpacing.sm),
                  const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ],
              ],
            ),
          );
        }).toList(),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 140),
          opacity: isBusy ? 0.6 : 1.0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: style.background,
              borderRadius: AppRadii.pillBorder,
              border: Border.all(color: style.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(style.icon, size: 15, color: style.dot),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: style.foreground,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: style.foreground,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RepairStatusPipeline extends StatelessWidget {
  final RepairStatus currentStatus;
  final bool isBusy;
  final Function(RepairStatus) onStatusSelected;

  const _RepairStatusPipeline({
    required this.currentStatus,
    required this.isBusy,
    required this.onStatusSelected,
  });

  @override
  Widget build(BuildContext context) {
    final statuses = RepairStatus.values;
    final currentIndex = currentStatus.index;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xxs,
          children: [
            const Text(
              'FLUJO DE REPARACIÓN',
              style: AppTypography.sectionEyebrow,
            ),
            Text(
              isBusy
                  ? 'Actualizando estado...'
                  : 'Haz clic en una etapa para actualizar el estado',
              style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 660) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < statuses.length; i++) ...[
                      Expanded(
                        child: _PipelineStepTile(
                          index: i,
                          status: statuses[i],
                          isCurrent: i == currentIndex,
                          isCompleted: i < currentIndex,
                          isBusy: isBusy,
                          onTap: () => onStatusSelected(statuses[i]),
                        ),
                      ),
                      if (i < statuses.length - 1)
                        SizedBox(
                          width: 14,
                          child: Center(
                            child: Container(
                              height: 2,
                              color: i < currentIndex
                                  ? AppColors.successBorder
                                  : AppColors.border,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              );
            }

            return Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (var i = 0; i < statuses.length; i++)
                  _PipelineCompactChip(
                    index: i,
                    status: statuses[i],
                    isCurrent: i == currentIndex,
                    isCompleted: i < currentIndex,
                    isBusy: isBusy,
                    onTap: () => onStatusSelected(statuses[i]),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PipelineStepTile extends StatelessWidget {
  final int index;
  final RepairStatus status;
  final bool isCurrent;
  final bool isCompleted;
  final bool isBusy;
  final VoidCallback onTap;

  const _PipelineStepTile({
    required this.index,
    required this.status,
    required this.isCurrent,
    required this.isCompleted,
    required this.isBusy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = statusStyleFor(status);
    final label = statusLabel(status);
    final canTap = !isBusy && !isCurrent;

    final Color bgColor;
    final Color borderColor;
    final double borderWidth;
    final Color textColor;
    final FontWeight fontWeight;

    if (isCurrent) {
      bgColor = style.background;
      borderColor = style.dot;
      borderWidth = 1.5;
      textColor = style.foreground;
      fontWeight = FontWeight.w700;
    } else if (isCompleted) {
      bgColor = AppColors.successSoft.withValues(alpha: 0.65);
      borderColor = AppColors.successBorder;
      borderWidth = 1.0;
      textColor = AppColors.successInk;
      fontWeight = FontWeight.w600;
    } else {
      bgColor = AppColors.surfaceMuted;
      borderColor = AppColors.border;
      borderWidth = 1.0;
      textColor = AppColors.inkSecondary;
      fontWeight = FontWeight.w500;
    }

    return Tooltip(
      message: isCurrent ? 'Estado actual: $label' : 'Cambiar estado a $label',
      child: Material(
        color: bgColor,
        borderRadius: AppRadii.mdBorder,
        child: InkWell(
          onTap: canTap ? onTap : null,
          borderRadius: AppRadii.mdBorder,
          hoverColor: AppColors.surfaceHover,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: AppRadii.mdBorder,
              border: Border.all(color: borderColor, width: borderWidth),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _PipelineNodeCircle(
                  index: index,
                  style: style,
                  isCurrent: isCurrent,
                  isCompleted: isCompleted,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: fontWeight,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PipelineCompactChip extends StatelessWidget {
  final int index;
  final RepairStatus status;
  final bool isCurrent;
  final bool isCompleted;
  final bool isBusy;
  final VoidCallback onTap;

  const _PipelineCompactChip({
    required this.index,
    required this.status,
    required this.isCurrent,
    required this.isCompleted,
    required this.isBusy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = statusStyleFor(status);
    final label = statusLabel(status);
    final canTap = !isBusy && !isCurrent;

    final Color bgColor;
    final Color borderColor;
    final Color textColor;

    if (isCurrent) {
      bgColor = style.background;
      borderColor = style.dot;
      textColor = style.foreground;
    } else if (isCompleted) {
      bgColor = AppColors.successSoft.withValues(alpha: 0.65);
      borderColor = AppColors.successBorder;
      textColor = AppColors.successInk;
    } else {
      bgColor = AppColors.surfaceMuted;
      borderColor = AppColors.border;
      textColor = AppColors.inkSecondary;
    }

    return Tooltip(
      message: isCurrent ? 'Estado actual: $label' : 'Cambiar estado a $label',
      child: Material(
        color: bgColor,
        borderRadius: AppRadii.pillBorder,
        child: InkWell(
          onTap: canTap ? onTap : null,
          borderRadius: AppRadii.pillBorder,
          hoverColor: AppColors.surfaceHover,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: AppRadii.pillBorder,
              border: Border.all(
                color: borderColor,
                width: isCurrent ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PipelineNodeCircle(
                  index: index,
                  style: style,
                  isCurrent: isCurrent,
                  isCompleted: isCompleted,
                  size: 20,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PipelineNodeCircle extends StatelessWidget {
  final int index;
  final StatusStyle style;
  final bool isCurrent;
  final bool isCompleted;
  final double size;

  const _PipelineNodeCircle({
    required this.index,
    required this.style,
    required this.isCurrent,
    required this.isCompleted,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) {
    if (isCurrent) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: style.dot, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon(style.icon, size: size * 0.56, color: Colors.white),
      );
    }

    if (isCompleted) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: AppColors.success,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.check_rounded,
          size: size * 0.58,
          color: Colors.white,
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.borderStrong),
      ),
      alignment: Alignment.center,
      child: Text(
        '${index + 1}',
        style: TextStyle(
          fontSize: size * 0.46,
          fontWeight: FontWeight.w700,
          color: AppColors.inkMuted,
          fontFeatures: AppTypography.tabularFigures,
        ),
      ),
    );
  }
}

class _CustomerReceptionCard extends StatelessWidget {
  final RepairTicket ticket;
  final String formattedDate;
  final VoidCallback onCopyPhone;

  const _CustomerReceptionCard({
    required this.ticket,
    required this.formattedDate,
    required this.onCopyPhone,
  });

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            icon: Icons.person_outline_rounded,
            title: 'Cliente y Recepción',
            padding: EdgeInsets.only(bottom: AppSpacing.xs),
          ),
          _DetailFieldBlock(
            label: 'NOMBRE DEL CLIENTE',
            child: SelectableText(
              ticket.customerName,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AppColors.inkPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          _DetailFieldBlock(
            label: 'TELÉFONO DE CONTACTO',
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    ticket.phoneNumber,
                    style: AppTypography.tabularBody.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                IconButton(
                  onPressed: onCopyPhone,
                  tooltip: 'Copiar teléfono',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.primarySoft,
                    foregroundColor: AppColors.primary,
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.smBorder,
                      side: BorderSide(color: AppColors.primaryBorder),
                    ),
                  ),
                  icon: const Icon(Icons.phone_outlined, size: 17),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          const Divider(),
          const SizedBox(height: AppSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _DetailFieldBlock(
                  label: 'RECIBIDO POR',
                  child: SelectableText(
                    ticket.receivedBy,
                    style: AppTypography.tabularBody,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _DetailFieldBlock(
                  label: 'FECHA DE RECEPCIÓN',
                  child: Text(formattedDate, style: AppTypography.tabularBody),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeviceConditionCard extends StatelessWidget {
  final RepairTicket ticket;

  const _DeviceConditionCard({required this.ticket});

  @override
  Widget build(BuildContext context) {
    final hasCondition = ticket.physicalCondition.trim().isNotEmpty;

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            icon: Icons.devices_other_rounded,
            title: 'Equipo y Condición Física',
            padding: EdgeInsets.only(bottom: AppSpacing.xs),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _DetailFieldBlock(
                  label: 'TIPO DE EQUIPO',
                  child: Row(
                    children: [
                      Icon(
                        deviceTypeIcon(ticket.deviceType),
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          deviceTypeLabel(ticket.deviceType, full: true),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _DetailFieldBlock(
                  label: 'MODELO',
                  child: SelectableText(
                    ticket.deviceModel.trim().isEmpty
                        ? 'Sin especificar'
                        : ticket.deviceModel,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: ticket.deviceModel.trim().isEmpty
                          ? AppColors.inkMuted
                          : AppColors.inkPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          const Divider(),
          const SizedBox(height: AppSpacing.xs),
          _DetailFieldBlock(
            label: 'CONDICIÓN FÍSICA Y ACCESORIOS',
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: AppRadii.smBorder,
                border: Border.all(color: AppColors.border),
              ),
              child: SelectableText(
                hasCondition
                    ? ticket.physicalCondition
                    : 'Sin observaciones registradas',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: hasCondition
                      ? AppColors.inkPrimary
                      : AppColors.inkMuted,
                  fontStyle: hasCondition ? FontStyle.normal : FontStyle.italic,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailFieldBlock extends StatelessWidget {
  final String label;
  final Widget child;

  const _DetailFieldBlock({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppTypography.sectionEyebrow),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

class _NarrativeCard extends StatelessWidget {
  final String title;
  final String content;
  final String emptyPlaceholder;
  final IconData icon;
  final Color accentColor;
  final Color headerTint;
  final Color borderColor;
  final Color iconColor;

  const _NarrativeCard({
    required this.title,
    required this.content,
    required this.emptyPlaceholder,
    required this.icon,
    required this.accentColor,
    required this.headerTint,
    required this.borderColor,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final hasContent = content.trim().isNotEmpty;

    return SurfaceCard(
      padding: EdgeInsets.zero,
      borderColor: borderColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 3, color: accentColor),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: headerTint,
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadii.xsBorder,
                    border: Border.all(color: borderColor),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 15, color: iconColor),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.inkPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: AppSpacing.cardPadding,
            child: SelectableText(
              hasContent ? content : emptyPlaceholder,
              style: TextStyle(
                fontSize: 14,
                height: 1.55,
                color: hasContent ? AppColors.inkPrimary : AppColors.inkMuted,
                fontStyle: hasContent ? FontStyle.normal : FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoGalleryTile extends StatefulWidget {
  final String imagePath;
  final int index;
  final int total;
  final VoidCallback onTap;

  const _PhotoGalleryTile({
    required this.imagePath,
    required this.index,
    required this.total,
    required this.onTap,
  });

  @override
  State<_PhotoGalleryTile> createState() => _PhotoGalleryTileState();
}

class _PhotoGalleryTileState extends State<_PhotoGalleryTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final fileName = p.basename(widget.imagePath);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: 'Ampliar $fileName',
        child: Material(
          color: AppColors.surface,
          borderRadius: AppRadii.mdBorder,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: AppRadii.mdBorder,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              decoration: BoxDecoration(
                borderRadius: AppRadii.mdBorder,
                border: Border.all(
                  color: _hovered ? AppColors.primary : AppColors.border,
                  width: _hovered ? 1.5 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(
                          color: AppColors.canvasSubtle,
                          child: Image.file(
                            File(widget.imagePath),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.broken_image_outlined,
                                    size: 28,
                                    color: AppColors.inkSubtle,
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'No disponible',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.inkMuted,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0F172A),
                              borderRadius: AppRadii.pillBorder,
                            ),
                            child: Text(
                              '${widget.index + 1} / ${widget.total}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                fontFeatures: AppTypography.tabularFigures,
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 140),
                              opacity: _hovered ? 1.0 : 0.0,
                              child: Container(
                                color: const Color(0x380F172A),
                                alignment: Alignment.center,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xE60F172A),
                                    borderRadius: AppRadii.pillBorder,
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.zoom_in_rounded,
                                        size: 15,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Ampliar',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      border: Border(top: BorderSide(color: AppColors.border)),
                    ),
                    child: Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
