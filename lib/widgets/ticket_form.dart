import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/services/mobile_upload_server.dart';
import 'package:tickx/services/ticket_media_store.dart';
import 'package:tickx/styles.dart';
import 'package:tickx/widgets/app_notification.dart';
import 'package:tickx/widgets/ticket_ui.dart';

class TicketForm extends StatefulWidget {
  final RepairTicket? ticketToEdit;
  final bool enableMobileUpload;
  final Future<bool> Function(RepairTicket) onSave;
  final VoidCallback onCancel;

  const TicketForm({
    super.key,
    this.ticketToEdit,
    this.enableMobileUpload = true,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<TicketForm> createState() => _TicketFormState();
}

class _TicketFormState extends State<TicketForm> {
  final _formKey = GlobalKey<FormState>();
  late final ScrollController _scrollController;

  late String _name;
  late String _receivedBy;
  late String _phone;
  late DeviceType _deviceType;
  late String _deviceModel;
  late String _issue;
  late String _condition;
  late String _assessment;
  late List<String> _imagePaths;

  bool _dragging = false;
  bool _submittedOnce = false;
  MobileUploadServer? _mobileUploadServer;
  String? _mobileUploadUrl;
  int _mobileReceivedCount = 0;
  bool _startingMobileServer = false;
  String? _mobileServerError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();

    final t = widget.ticketToEdit;
    _name = t?.customerName ?? '';
    _receivedBy = t?.receivedBy ?? '';
    _phone = t?.phoneNumber ?? '';
    _deviceType = t?.deviceType ?? DeviceType.laptop;
    _deviceModel = t?.deviceModel ?? '';
    _issue = t?.customerReportedIssue ?? '';
    _condition = t?.physicalCondition ?? '';
    _assessment = t?.technicianAssessment ?? '';
    _imagePaths = List<String>.from(t?.imagePaths ?? []);

    if (widget.ticketToEdit == null && widget.enableMobileUpload) {
      _startMobileUploadServer();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _mobileUploadServer?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.ticketToEdit != null;
    final showMobileUpload =
        widget.ticketToEdit == null && widget.enableMobileUpload;

    return Form(
      key: _formKey,
      autovalidateMode: _submittedOnce
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: ColoredBox(
        color: AppColors.canvas,
        child: Column(
          children: [
            _buildHeader(context, isEditing),
            Expanded(
              child: Scrollbar(
                controller: _scrollController,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xl,
                    vertical: AppSpacing.lg,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCustomerSection(),
                          const SizedBox(height: AppSpacing.md),
                          _buildDeviceAndConditionSection(context),
                          const SizedBox(height: AppSpacing.md),
                          _buildEvidenceSection(context, showMobileUpload),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _buildBottomActionBar(context, isEditing),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isEditing) {
    final textTheme = Theme.of(context).textTheme;
    final existing = widget.ticketToEdit;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 680;
              final titleBlock = Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  DeviceAvatar(deviceType: _deviceType, size: 42),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isEditing
                              ? 'Editar Registro'
                              : 'Nuevo Registro de Equipo',
                          style: textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isEditing
                              ? 'Actualiza los datos del cliente, la valoración técnica o la evidencia fotográfica.'
                              : 'Registra los datos de recepción, la condición inicial y las fotografías del equipo.',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final contextChips = Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (existing != null) ...[
                    _HeaderContextPill(
                      icon: Icons.tag_rounded,
                      label: existing.id,
                      backgroundColor: AppColors.surfaceMuted,
                      borderColor: AppColors.border,
                      foregroundColor: AppColors.inkSecondary,
                      tabular: true,
                    ),
                    StatusBadge(status: existing.status, compact: true),
                  ] else
                    const _HeaderContextPill(
                      icon: Icons.assignment_add,
                      label: 'Nuevo ingreso',
                      backgroundColor: AppColors.primarySoft,
                      borderColor: AppColors.primaryBorder,
                      foregroundColor: AppColors.primaryInk,
                    ),
                ],
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: AppSpacing.sm),
                    contextChips,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: AppSpacing.md),
                  contextChips,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCustomerSection() {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            icon: Icons.person_outline_rounded,
            title: 'Datos del Cliente y Recepción',
            subtitle:
                'Contacto del cliente y responsable de recibir el equipo en taller',
            padding: EdgeInsets.only(bottom: AppSpacing.md),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final nameField = _buildTextField(
                fieldKey: 'Nombre del Cliente',
                label: 'Nombre del Cliente',
                hintText: 'Nombre completo del cliente',
                initialValue: _name,
                onSave: (v) => _name = v,
                icon: Icons.person_outline_rounded,
                textInputAction: TextInputAction.next,
              );
              final phoneField = _buildTextField(
                fieldKey: 'Teléfono',
                label: 'Teléfono',
                hintText: 'Ej: 555-123-4567',
                initialValue: _phone,
                onSave: (v) => _phone = v,
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
              );

              if (constraints.maxWidth >= 560) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: nameField),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: phoneField),
                  ],
                );
              }

              return Column(
                children: [
                  nameField,
                  const SizedBox(height: AppSpacing.md),
                  phoneField,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          _buildTextField(
            fieldKey: 'Quién recibe el dispositivo',
            label: 'Quién recibe el dispositivo',
            hintText: 'Nombre de quien atiende en mostrador o taller',
            initialValue: _receivedBy,
            onSave: (v) => _receivedBy = v,
            icon: Icons.badge_outlined,
            textInputAction: TextInputAction.next,
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceAndConditionSection(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            icon: Icons.devices_other_rounded,
            title: 'Dispositivo y Condición',
            subtitle:
                'Tipo de equipo, modelo, falla reportada y estado físico al ingreso',
            padding: EdgeInsets.only(bottom: AppSpacing.md),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final selectorBlock = _buildDeviceTypeSelector(context);
              final modelField = _buildTextField(
                fieldKey: 'Modelo del dispositivo',
                label: 'Modelo del dispositivo',
                hintText: 'Ej: HP Pavilion 15, iPhone 13, iPad Air',
                initialValue: _deviceModel,
                onSave: (v) => _deviceModel = v,
                icon: Icons.memory_rounded,
                textInputAction: TextInputAction.next,
              );

              if (constraints.maxWidth >= 820) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: selectorBlock),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      flex: 4,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: modelField,
                      ),
                    ),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  selectorBlock,
                  const SizedBox(height: AppSpacing.md),
                  modelField,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          _buildTextField(
            fieldKey: 'Problema Reportado (Cliente)',
            label: 'Problema Reportado (Cliente)',
            hintText: 'Describe la falla o síntoma que menciona el cliente',
            initialValue: _issue,
            onSave: (v) => _issue = v,
            icon: Icons.report_problem_outlined,
            minLines: 2,
            maxLines: 4,
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final conditionField = _buildTextField(
                fieldKey: 'Ej: Bisagras rotas, cargador incluido, sin batería',
                label: 'Estado físico y accesorios',
                hintText: 'Ej: Bisagras rotas, cargador incluido, sin batería',
                initialValue: _condition,
                onSave: (v) => _condition = v,
                icon: Icons.visibility_outlined,
                minLines: 3,
                maxLines: 4,
              );
              final assessmentField = _buildTextField(
                fieldKey: 'Problemas que vemos al recibir',
                label: 'Diagnóstico inicial (técnico)',
                hintText:
                    'Observaciones técnicas, daños o fallas detectadas al recibir',
                initialValue: _assessment,
                onSave: (v) => _assessment = v,
                icon: Icons.build_outlined,
                minLines: 3,
                maxLines: 4,
              );

              if (constraints.maxWidth >= 680) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: conditionField),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: assessmentField),
                  ],
                );
              }

              return Column(
                children: [
                  conditionField,
                  const SizedBox(height: AppSpacing.md),
                  assessmentField,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceTypeSelector(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tipo de dispositivo', style: textTheme.titleSmall),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: DeviceType.values.map((type) {
            final isSelected = _deviceType == type;
            final fullLabel = deviceTypeLabel(type, full: true);

            return Tooltip(
              message: fullLabel,
              child: Semantics(
                button: true,
                selected: isSelected,
                enabled: !_saving,
                label: fullLabel,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _saving
                        ? null
                        : () => setState(() => _deviceType = type),
                    borderRadius: AppRadii.mdBorder,
                    hoverColor: isSelected
                        ? AppColors.primarySoft
                        : AppColors.surfaceHover,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primarySoft
                            : AppColors.surfaceMuted,
                        borderRadius: AppRadii.mdBorder,
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.border,
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            deviceTypeIcon(type),
                            size: 18,
                            color: _saving
                                ? AppColors.inkSubtle
                                : (isSelected
                                      ? AppColors.primary
                                      : AppColors.inkSecondary),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            deviceTypeLabel(type),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: _saving
                                  ? AppColors.inkSubtle
                                  : (isSelected
                                        ? AppColors.primaryInk
                                        : AppColors.inkSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildEvidenceSection(BuildContext context, bool showMobileUpload) {
    final textTheme = Theme.of(context).textTheme;

    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            icon: Icons.photo_library_outlined,
            title: 'Evidencia Fotográfica',
            subtitle:
                'Agrega imágenes desde tu equipo, arrástralas o súbelas desde un celular',
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            trailing: _imagePaths.isEmpty
                ? null
                : Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: AppRadii.pillBorder,
                      border: Border.all(color: AppColors.primaryBorder),
                    ),
                    child: Text(
                      '${_imagePaths.length} ${_imagePaths.length == 1 ? 'foto' : 'fotos'}',
                      style: AppTypography.tabularMeta.copyWith(
                        color: AppColors.primaryInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
          ),
          if (showMobileUpload)
            LayoutBuilder(
              builder: (context, constraints) {
                final dropzone = _buildImageDropzone(
                  context,
                  minHeight: constraints.maxWidth >= 720 ? 276 : 180,
                );
                final mobilePanel = _buildMobileUploadPanel(context);

                if (constraints.maxWidth >= 720) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: dropzone),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(flex: 6, child: mobilePanel),
                    ],
                  );
                }

                return Column(
                  children: [
                    dropzone,
                    const SizedBox(height: AppSpacing.md),
                    mobilePanel,
                  ],
                );
              },
            )
          else
            _buildImageDropzone(context, minHeight: 168),
          const SizedBox(height: AppSpacing.md),
          if (_imagePaths.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: AppRadii.mdBorder,
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppColors.inkMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Aún no hay fotos adjuntas. Las imágenes agregadas podrán ordenarse aquí.',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Text(
                  'Orden de imágenes',
                  style: textTheme.titleSmall?.copyWith(
                    color: AppColors.inkPrimary,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    '· Arrastra desde el indicador para cambiar la portada',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            _buildReorderableImageList(context),
          ],
        ],
      ),
    );
  }

  Widget _buildImageDropzone(
    BuildContext context, {
    required double minHeight,
  }) {
    final textTheme = Theme.of(context).textTheme;

    return DropTarget(
      onDragEntered: (_) {
        if (!_saving) {
          setState(() => _dragging = true);
        }
      },
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (detail) {
        setState(() => _dragging = false);
        if (_saving) {
          return;
        }
        final paths = detail.files.map((f) => f.path).toList();
        _addImages(paths);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: double.infinity,
        constraints: BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: _dragging ? AppColors.primarySoft : AppColors.surfaceMuted,
          borderRadius: AppRadii.lgBorder,
          border: Border.all(
            color: _dragging ? AppColors.primary : AppColors.borderStrong,
            width: _dragging ? 2.0 : 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _dragging ? AppColors.surface : AppColors.primarySoft,
                borderRadius: AppRadii.lgBorder,
                border: Border.all(
                  color: _dragging
                      ? AppColors.primary
                      : AppColors.primaryBorder,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.cloud_upload_outlined,
                size: 24,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _dragging ? 'Suelta las imágenes aquí' : 'Arrastra imágenes aquí',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                color: _dragging ? AppColors.primaryInk : AppColors.inkPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'JPG, PNG o WebP',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.inkMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickImages,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: const Text('Seleccionar imágenes'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileUploadPanel(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (_startingMobileServer) {
      return Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 276),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.infoSoft,
          borderRadius: AppRadii.lgBorder,
          border: Border.all(color: AppColors.infoBorder),
        ),
        child: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  'Iniciando sesión para carga desde celular…',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.infoInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_mobileServerError != null) {
      return Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 276),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.dangerSoft,
          borderRadius: AppRadii.lgBorder,
          border: Border.all(color: AppColors.dangerBorder),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 20,
                  color: AppColors.danger,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'No se pudo activar carga móvil',
                    style: textTheme.titleSmall?.copyWith(
                      color: AppColors.dangerInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _mobileServerError!,
              style: textTheme.bodySmall?.copyWith(color: AppColors.dangerInk),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: _saving ? null : _startMobileUploadServer,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    if (_mobileUploadUrl == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: AppRadii.lgBorder,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: AppRadii.smBorder,
                  border: Border.all(color: AppColors.successBorder),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.qr_code_2_rounded,
                  size: 18,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Subir desde celular',
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.inkPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: AppRadii.pillBorder,
                  border: Border.all(color: AppColors.successBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'Misma Wi‑Fi',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.successInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Escanea el QR con tu celular y elige fotos de la galería o toma una nueva. Se agregarán a este ticket.',
            style: textTheme.bodySmall?.copyWith(color: AppColors.inkSecondary),
          ),
          if (_mobileReceivedCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: AppRadii.smBorder,
                border: Border.all(color: AppColors.successBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _mobileReceivedCount == 1
                          ? '1 foto recibida desde el celular'
                          : '$_mobileReceivedCount fotos recibidas desde el celular',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.successInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: AppRadii.mdBorder,
                border: Border.all(color: AppColors.border),
                boxShadow: AppShadows.subtle,
              ),
              child: QrImageView(
                data: _mobileUploadUrl!,
                size: 144,
                backgroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'El enlace vence al cerrar el formulario',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.inkMuted,
                fontSize: 11.5,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final urlField = Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadii.smBorder,
                  border: Border.all(color: AppColors.border),
                ),
                child: SelectableText(
                  _mobileUploadUrl!,
                  maxLines: 1,
                  style: AppTypography.tabularMeta.copyWith(
                    fontSize: 12,
                    color: AppColors.inkSecondary,
                  ),
                ),
              );
              final copyButton = OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final url = _mobileUploadUrl!;
                        await Clipboard.setData(ClipboardData(text: url));
                        if (!context.mounted) {
                          return;
                        }
                        AppNotification.show(
                          context,
                          message: 'Enlace copiado',
                          type: AppNotificationType.info,
                        );
                      },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copiar enlace'),
              );

              if (constraints.maxWidth < 340) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    urlField,
                    const SizedBox(height: AppSpacing.xs),
                    copyButton,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: urlField),
                  const SizedBox(width: AppSpacing.xs),
                  copyButton,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildReorderableImageList(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final pathOccurrences = <String, int>{};
    final itemKeys = _imagePaths
        .map((path) {
          final count = (pathOccurrences[path] ?? 0) + 1;
          pathOccurrences[path] = count;
          return ValueKey('ticket-photo-$path-$count');
        })
        .toList(growable: false);

    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: _imagePaths.length,
      proxyDecorator: (child, index, animation) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            return Material(
              color: Colors.transparent,
              elevation: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: AppRadii.mdBorder,
                  boxShadow: AppShadows.floating,
                ),
                child: child,
              ),
            );
          },
          child: child,
        );
      },
      onReorder: (oldIndex, newIndex) {
        if (_saving) {
          return;
        }
        setState(() {
          if (newIndex > oldIndex) {
            newIndex -= 1;
          }
          final item = _imagePaths.removeAt(oldIndex);
          _imagePaths.insert(newIndex, item);
        });
      },
      itemBuilder: (context, index) {
        final path = _imagePaths[index];
        final isPrimary = index == 0;
        final isMobileUpload = p.split(path).contains('upload_sessions');

        return Container(
          key: itemKeys[index],
          margin: EdgeInsets.only(
            bottom: index == _imagePaths.length - 1 ? 0 : AppSpacing.xs,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: AppRadii.mdBorder,
            border: Border.all(
              color: isPrimary ? AppColors.primaryBorder : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isPrimary ? AppColors.primarySoft : AppColors.surface,
                  borderRadius: AppRadii.pillBorder,
                  border: Border.all(
                    color: isPrimary
                        ? AppColors.primaryBorder
                        : AppColors.border,
                  ),
                ),
                child: Text(
                  isPrimary ? '#1 Principal' : '#${index + 1}',
                  style: AppTypography.tabularMeta.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isPrimary
                        ? AppColors.primaryInk
                        : AppColors.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                width: 52,
                height: 52,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColors.canvasSubtle,
                  borderRadius: AppRadii.smBorder,
                  border: Border.all(color: AppColors.border),
                ),
                child: Image.file(
                  File(path),
                  width: 52,
                  height: 52,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        size: 22,
                        color: AppColors.inkMuted,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.basename(path),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isMobileUpload
                          ? 'Subida desde celular'
                          : (isPrimary
                                ? 'Imagen principal en detalle y PDF'
                                : 'Evidencia adjunta'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              ReorderableDragStartListener(
                index: index,
                enabled: !_saving,
                child: MouseRegion(
                  cursor: _saving
                      ? SystemMouseCursors.basic
                      : SystemMouseCursors.grab,
                  child: Tooltip(
                    message: 'Arrastrar para reordenar',
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.drag_indicator_rounded,
                        size: 20,
                        color: _saving
                            ? AppColors.inkSubtle
                            : AppColors.inkMuted,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: _saving
                    ? null
                    : () {
                        setState(() {
                          _imagePaths.removeAt(index);
                        });
                      },
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                color: AppColors.danger,
                tooltip: 'Quitar',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomActionBar(BuildContext context, bool isEditing) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _saving
                      ? 'Guardando registro y procesando fotografías...'
                      : (isEditing
                            ? 'Los cambios se aplicarán al guardar.'
                            : 'Todos los campos de texto son requeridos.'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.inkMuted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              TextButton.icon(
                onPressed: _saving ? null : widget.onCancel,
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Cancelar'),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : Icon(
                        isEditing ? Icons.save_rounded : Icons.check_rounded,
                        size: 18,
                      ),
                label: Text(
                  _saving
                      ? 'Guardando...'
                      : (isEditing ? 'Guardar Cambios' : 'Crear Registro'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required String fieldKey,
    required String label,
    String? hintText,
    required String initialValue,
    required void Function(String) onSave,
    required IconData icon,
    int? minLines,
    int maxLines = 1,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) {
    final isMultiline = maxLines > 1;

    return TextFormField(
      key: ValueKey('ticket-field-$fieldKey'),
      initialValue: initialValue,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        prefixIcon: isMultiline
            ? Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Icon(icon),
              )
            : Icon(icon),
        alignLabelWithHint: isMultiline,
      ),
      enabled: !_saving,
      minLines: minLines,
      maxLines: maxLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      validator: (v) => v == null || v.trim().isEmpty ? 'Requerido' : null,
      onSaved: (v) => onSave(v ?? ''),
    );
  }

  Future<void> _pickImages() async {
    if (_saving) {
      return;
    }
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      );

      if (result == null || result.files.isEmpty) {
        return;
      }

      final selected = result.paths.whereType<String>().toList();
      _addImages(selected);
    } catch (error) {
      if (mounted) {
        AppNotification.show(
          context,
          message: 'No se pudieron seleccionar las imágenes: $error',
          type: AppNotificationType.error,
        );
      }
    }
  }

  void _addImages(List<String> newPaths) {
    if (_saving) {
      return;
    }
    final rejected = <String>[];
    setState(() {
      for (final path in newPaths) {
        final extension = p.extension(path).toLowerCase();
        if (!TicketMediaStore.supportedExtensions.contains(extension)) {
          rejected.add(p.basename(path));
          continue;
        }
        if (!_imagePaths.contains(path)) {
          _imagePaths.add(path);
        }
      }
    });

    if (rejected.isNotEmpty && mounted) {
      AppNotification.show(
        context,
        message:
            'Se ignoraron archivos que no son JPG, PNG o WebP: '
            '${rejected.join(', ')}',
        type: AppNotificationType.warning,
      );
    }
  }

  Future<void> _startMobileUploadServer() async {
    setState(() {
      _startingMobileServer = true;
      _mobileServerError = null;
      _mobileUploadUrl = null;
      _mobileReceivedCount = 0;
    });

    try {
      await _mobileUploadServer?.stop();
      final server = MobileUploadServer();
      final url = await server.start(
        onImageUploaded: (savedPath) {
          if (!mounted) {
            return;
          }
          setState(() {
            _mobileReceivedCount += 1;
            if (!_imagePaths.contains(savedPath)) {
              _imagePaths.add(savedPath);
            }
          });
        },
      );

      if (!mounted) {
        await server.stop();
        return;
      }

      setState(() {
        _mobileUploadServer = server;
        _mobileUploadUrl = url;
        _startingMobileServer = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _mobileServerError = e.toString();
        _startingMobileServer = false;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    if (!_formKey.currentState!.validate()) {
      if (!_submittedOnce) {
        setState(() => _submittedOnce = true);
      }
      return;
    }
    _formKey.currentState!.save();

    final existing = widget.ticketToEdit;
    final ticket = existing != null
        ? existing.copyWith(
            customerName: _name.trim(),
            receivedBy: _receivedBy.trim(),
            phoneNumber: _phone.trim(),
            deviceType: _deviceType,
            deviceModel: _deviceModel.trim(),
            customerReportedIssue: _issue.trim(),
            physicalCondition: _condition.trim(),
            technicianAssessment: _assessment.trim(),
            imagePaths: List<String>.from(_imagePaths),
          )
        : RepairTicket(
            id: '',
            customerName: _name.trim(),
            receivedBy: _receivedBy.trim(),
            phoneNumber: _phone.trim(),
            deviceType: _deviceType,
            deviceModel: _deviceModel.trim(),
            customerReportedIssue: _issue.trim(),
            physicalCondition: _condition.trim(),
            technicianAssessment: _assessment.trim(),
            imagePaths: List<String>.from(_imagePaths),
            dateReceived: DateTime.now(),
          );

    setState(() => _saving = true);
    final saved = await widget.onSave(ticket);
    if (!mounted) {
      return;
    }
    setState(() => _saving = false);
    if (!saved) {
      // El padre ya mostró la notificación con el motivo del error.
      return;
    }
  }
}

class _HeaderContextPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color foregroundColor;
  final bool tabular;

  const _HeaderContextPill({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.foregroundColor,
    this.tabular = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AppRadii.pillBorder,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foregroundColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: foregroundColor,
              fontFeatures: tabular ? AppTypography.tabularFigures : null,
            ),
          ),
        ],
      ),
    );
  }
}
