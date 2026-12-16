import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/chamba_card.dart';
import '../../data/models/job_request.dart';
import '../state/app_state.dart';
import '../widgets/chamba_interactive_map.dart';
import '../widgets/topup_wallet_sheet.dart';
import 'edit_profile_screen.dart';
import 'notifications_sheet.dart';
import 'settings_screen.dart';
import 'support_screen.dart';
import 'welcome_screen.dart';

class UserProfileScreen extends StatelessWidget {
  final AppState appState;

  const UserProfileScreen({super.key, required this.appState});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Mi Perfil',
          style: AppTypography.headlineSm.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: AppColors.primary),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(appState: appState),
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // User Header Card
            ChambaCard(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      appState.userInitials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                appState.clientName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.headlineSm.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.neutral,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.verified,
                              size: 18,
                              color: AppColors.tertiary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          appState.clientDistrict,
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          appState.clientPhone,
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Metrics Summary
            Row(
              children: [
                Expanded(
                  child: _buildMetricTile(
                    '${appState.clientJobsCount}',
                    'Publicadas',
                    Icons.post_add,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricTile(
                    '${appState.clientCompletedJobsCount}',
                    'Completadas',
                    Icons.task_alt,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricTile(
                    '${appState.clientJobs.where((j) => j.status != JobStatus.completed && j.status != JobStatus.cancelled && j.status != JobStatus.refunded).length}',
                    'En curso',
                    Icons.pending_actions,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Mode Switcher Banner
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                appState.switchRole(UserRole.worker);
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, Color(0xFF284B5D)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1F173B4D),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.handyman_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cambiar a Modo Chambeador',
                            style: AppTypography.labelLg.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Gana dinero ofreciendo tus servicios',
                            style: AppTypography.labelSm.copyWith(
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.swap_horiz, color: Colors.white),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Options List
            _buildOptionTile(
              context,
              icon: Icons.manage_accounts_outlined,
              title: 'Actualizar Datos y Seguridad',
              subtitle: 'Nombre, celular, dirección y contraseña',
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => EditProfileScreen(appState: appState),
                  ),
                );
              },
            ),
            _buildOptionTile(
              context,
              icon: Icons.notifications_outlined,
              title: 'Notificaciones',
              subtitle: 'Avisos de ofertas y estado de servicios',
              badgeCount: appState.unreadNotificationsCount,
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => NotificationsSheet(appState: appState),
                );
              },
            ),
            _buildOptionTile(
              context,
              icon: Icons.location_on_outlined,
              title: 'Direcciones Frecuentes',
              subtitle: appState.clientAddress,
              onTap: () => _showAddressesModal(context),
            ),
            ListenableBuilder(
              listenable: appState,
              builder: (context, _) {
                if (appState.walletSummary == null &&
                    !appState.isLoadingWallet &&
                    !appState.authState.useMockData &&
                    appState.authToken != null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    appState.fetchWallet();
                  });
                }
                final available =
                    appState.walletSummary?.availableBalance ?? 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ChambaCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_outlined,
                            color: AppColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Saldo CHAMBA',
                                style: AppTypography.bodyLgMedium.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              Text(
                                'S/ ${available.toStringAsFixed(2)} disponible',
                                style: AppTypography.labelSm.copyWith(
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => showTopupWalletSheet(
                            context,
                            appState: appState,
                          ),
                          child: const Text(
                            'Cargar saldo',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            _buildOptionTile(
              context,
              icon: Icons.shield_outlined,
              title: 'Seguridad y DNI Declarado',
              subtitle: appState.currentWorkerProfile.dni.length == 8
                  ? 'DNI ****${appState.currentWorkerProfile.dni.substring(4)} declarado'
                  : 'Sin DNI declarado',
              onTap: () => _showDniVerificationModal(context),
            ),
            SupportPendingBanner(appState: appState),
            _buildOptionTile(
              context,
              icon: Icons.help_outline,
              title: 'Soporte y Ayuda',
              subtitle: 'Tickets de ayuda y atención al usuario',
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SupportScreen(appState: appState),
                  ),
                );
              },
            ),
            _buildOptionTile(
              context,
              icon: Icons.logout,
              title: 'Cerrar Sesión',
              subtitle: 'Salir de la cuenta de manera segura',
              textColor: AppColors.error,
              onTap: () async {
                await appState.logout();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (_) => WelcomeScreen(appState: appState),
                    ),
                    (route) => false,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(String value, String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x14202D33)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.secondary),
          const SizedBox(height: 8),
          Text(
            value,
            style: AppTypography.headlineSm.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: AppTypography.labelSm.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    int? badgeCount,
    Color? textColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0),
      child: ChambaCard(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                color: textColor ?? AppColors.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.bodyLgMedium.copyWith(
                      fontWeight: FontWeight.w700,
                      color: textColor ?? AppColors.neutral,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.labelSm.copyWith(
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (badgeCount != null && badgeCount > 0)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            const Icon(Icons.chevron_right, color: AppColors.muted, size: 20),
          ],
        ),
      ),
    );
  }

  void _showAddressesModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        List<Map<String, dynamic>>? remoteAddresses;
        bool isLoading = !AppConfig.useMockData && appState.authToken != null;
        bool requested = false;

        Future<void> reloadAddresses(StateSetter setModalState) async {
          final token = appState.authToken;
          if (AppConfig.useMockData || token == null) {
            setModalState(() => isLoading = false);
            return;
          }
          try {
            final list = await appState.profileApi.listAddresses(token: token);
            setModalState(() {
              remoteAddresses = list;
              isLoading = false;
            });
          } catch (_) {
            setModalState(() => isLoading = false);
          }
        }

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            if (!requested) {
              requested = true;
              if (isLoading) {
                reloadAddresses(setModalState);
              }
            }

            final addresses = remoteAddresses ?? [];

            return Material(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SafeArea(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 44,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0x33202D33),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Mis Direcciones Guardadas',
                          style: AppTypography.headlineSm.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Selecciona o administra las direcciones para tus solicitudes en Chiclayo',
                          style: AppTypography.labelSm.copyWith(color: AppColors.muted),
                        ),
                        const SizedBox(height: 16),
                        if (isLoading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (addresses.isEmpty) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.secondary.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.home_outlined,
                                  color: AppColors.secondary,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Text(
                                            'Casa (Principal)',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.secondary
                                                  .withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'Por defecto',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: AppColors.secondary,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${appState.clientAddress}, ${appState.clientDistrict}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.check_circle,
                                  color: AppColors.secondary,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          ...addresses.map((addr) {
                            final id = addr['id']?.toString() ?? '';
                            final label = addr['label']?.toString() ?? 'Dirección';
                            final addressText = addr['address']?.toString() ?? '';
                            final district = addr['district']?.toString() ?? 'Chiclayo';
                            final isDefault = addr['isDefault'] == true;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () async {
                                  final token = appState.authToken;
                                  if (token == null || id.isEmpty) return;
                                  try {
                                    await appState.profileApi.setDefaultAddress(
                                      token: token,
                                      addressId: id,
                                    );
                                    await appState.updateProfileData(
                                      fullName: appState.clientName,
                                      phone: appState.currentUser?.phone ?? '',
                                      district: district,
                                      address: addressText,
                                    );
                                    await reloadAddresses(setModalState);
                                  } catch (_) {}
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isDefault
                                        ? AppColors.surfaceContainerLow
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isDefault
                                          ? AppColors.secondary.withValues(alpha: 0.4)
                                          : const Color(0x1F202D33),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isDefault
                                            ? Icons.home_outlined
                                            : Icons.place_outlined,
                                        color: isDefault
                                            ? AppColors.secondary
                                            : AppColors.primary,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    label,
                                                    style: const TextStyle(
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 13.5,
                                                    ),
                                                  ),
                                                ),
                                                if (isDefault) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: AppColors.secondary
                                                          .withValues(alpha: 0.15),
                                                      borderRadius:
                                                          BorderRadius.circular(6),
                                                    ),
                                                    child: const Text(
                                                      'Por defecto',
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        color: AppColors.secondary,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '$addressText, $district',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isDefault)
                                        const Icon(
                                          Icons.check_circle,
                                          color: AppColors.secondary,
                                          size: 20,
                                        )
                                      else
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            color: AppColors.muted,
                                            size: 20,
                                          ),
                                          onPressed: () async {
                                            final token = appState.authToken;
                                            if (token == null || id.isEmpty) return;
                                            try {
                                              await appState.profileApi.deleteAddress(
                                                token: token,
                                                addressId: id,
                                              );
                                              await reloadAddresses(setModalState);
                                            } catch (_) {}
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(
                            Icons.add_location_alt_outlined,
                            color: AppColors.primary,
                          ),
                          label: const Text(
                            'Agregar Nueva Dirección',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: AppColors.primary),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () async {
                            final saved = await _showAddAddressDialog(context);
                            if (saved == true) {
                              await reloadAddresses(setModalState);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<bool?> _showAddAddressDialog(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final labelCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final referenceCtrl = TextEditingController();
    final districts = ChambaInteractiveMap.chiclayoDistricts.keys.toList();
    var selectedDistrict = districts.first;
    var makeDefault = true;

    return showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              title: const Text('Nueva Dirección en Chiclayo'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: labelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nombre (ej. Casa, Oficina)',
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'Ingresa un nombre' : null,
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: selectedDistrict,
                        decoration: const InputDecoration(labelText: 'Distrito'),
                        items: districts
                            .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDialogState(() => selectedDistrict = v);
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: addressCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Dirección exacta (calle y número)',
                        ),
                        validator: (v) => v == null || v.trim().length < 5
                            ? 'Ingresa la dirección exacta'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: referenceCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Referencia (opcional)',
                        ),
                      ),
                      const SizedBox(height: 6),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: makeDefault,
                        title: const Text('Usar como dirección principal'),
                        onChanged: (v) =>
                            setDialogState(() => makeDefault = v ?? true),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    final coords = ChambaInteractiveMap.chiclayoDistricts[selectedDistrict];
                    final token = appState.authToken;
                    if (!AppConfig.useMockData && token != null) {
                      try {
                        await appState.profileApi.createAddress(
                          token: token,
                          label: labelCtrl.text.trim(),
                          address: addressCtrl.text.trim(),
                          district: selectedDistrict,
                          reference: referenceCtrl.text.trim().isEmpty
                              ? null
                              : referenceCtrl.text.trim(),
                          latitude: coords?.latitude ?? appState.userLatitude,
                          longitude: coords?.longitude ?? appState.userLongitude,
                          isDefault: makeDefault,
                        );
                      } catch (_) {}
                    }
                    if (makeDefault) {
                      await appState.updateProfileData(
                        fullName: appState.clientName,
                        phone: appState.currentUser?.phone ?? '',
                        district: selectedDistrict,
                        address: addressCtrl.text.trim(),
                      );
                    }
                    if (dialogCtx.mounted) Navigator.of(dialogCtx).pop(true);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('📍 Dirección guardada correctamente.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  child: const Text('Guardar', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showDniVerificationModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0x33202D33),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Text(
                        'Identidad y Garantías',
                        style: AppTypography.headlineSm.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'El DNI ingresado es declarado por el usuario y no cuenta con cotejo externo ni validación de antecedentes.',
                    style: AppTypography.labelSm.copyWith(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x1F173B4D)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.badge_outlined, color: AppColors.primary, size: 28),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('DNI declarado', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                              const SizedBox(height: 2),
                              Text(
                                appState.currentWorkerProfile.dni.length == 8
                                    ? '****${appState.currentWorkerProfile.dni.substring(4)}'
                                    : 'No declarado',
                                style: const TextStyle(fontSize: 13, color: AppColors.neutral, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          appState.currentWorkerProfile.dni.length == 8
                              ? Icons.check_circle_outline
                              : Icons.info_outline,
                          color: appState.currentWorkerProfile.dni.length == 8
                              ? AppColors.secondary
                              : AppColors.muted,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Entendido', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

}
