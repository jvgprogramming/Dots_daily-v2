import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/layout/page_header.dart';
import '../widgets/layout/responsive.dart';
import '../widgets/motion.dart';
import '../widgets/ui/buttons.dart';
import '../widgets/ui/editorial.dart';
import '../widgets/ui/surfaces.dart';
import 'dashboard_page.dart' show profileAvatarTag;

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final patient = user?.patient;
    final p = context.palette;

    return Scaffold(
      backgroundColor: p.background,
      body: PageBackdrop(
        child: PageScroll(
          children: [
            const PageHeader(
              showBack: true,
              light: 'Your',
              bold: 'Profile',
              icon: Icons.person_rounded,
            ),
            const SizedBox(height: AppSpace.lg),

            // Profile header — the avatar morphs in from the home screen.
            SurfaceCard(
              radius: AppRadius.card,
              elevation: Elevation.floating,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                children: [
                  AvatarCircle(
                    initials: user?.initials ?? '',
                    size: 96,
                    heroTag: profileAvatarTag,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    user?.fullName ?? '',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user?.email ?? '',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: p.textSecondary),
                  ),
                  if (user?.phone != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      user!.phone!,
                      style: TextStyle(fontSize: 14, color: p.textSecondary),
                    ),
                  ],
                  const SizedBox(height: 12),
                  StatusChip(
                    label: 'Patient',
                    icon: Icons.verified_user_rounded,
                    color: p.primaryStrong,
                    background: p.primarySoft,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.lg),

            // Personal Information section
            if (patient != null) ...[
              FadeSlideIn(
                index: 2,
                child: _buildSection(
                  context,
                  Icons.person_outline,
                  'Personal Information',
                  [
                    _InfoItem(
                      label: 'Date of Birth',
                      value: patient.dateOfBirth != null
                          ? _formatDate(patient.dateOfBirth!)
                          : 'Not set',
                    ),
                    _InfoItem(
                      label: 'Gender',
                      value: patient.gender != null
                          ? _capitalize(patient.gender!)
                          : 'Not set',
                    ),
                    _InfoItem(
                      label: 'Occupation',
                      value: patient.occupation ?? 'Not set',
                    ),
                    _InfoItem(
                      label: 'Nationality',
                      value: patient.nationality ?? 'Not set',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.md),

              // Contact & Address
              FadeSlideIn(
                index: 3,
                child: _buildSection(
                  context,
                  Icons.location_on_outlined,
                  'Address & Contact',
                  [
                    _InfoItem(
                      label: 'Address',
                      value: patient.address ?? 'Not set',
                    ),
                    _InfoItem(
                      label: 'Emergency Contact',
                      value: patient.emergencyContactName ?? 'Not set',
                    ),
                    _InfoItem(
                      label: 'Emergency Phone',
                      value: patient.emergencyContactPhone ?? 'Not set',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.md),

              // Medical Info
              FadeSlideIn(
                index: 4,
                child: _buildSection(
                  context,
                  Icons.medical_services_outlined,
                  'Medical Information',
                  [
                    _InfoItem(
                      label: 'Health ID Number',
                      value: patient.healthIdNumber ?? 'Not set',
                    ),
                    _InfoItem(
                      label: 'Referred By',
                      value: patient.referredBy ?? 'Not set',
                    ),
                    _InfoItem(
                      label: 'Registered',
                      value: patient.registeredAt != null
                          ? _formatDate(patient.registeredAt!)
                          : 'Not set',
                    ),
                  ],
                ),
              ),
            ] else ...[
              // No patient profile linked
              FadeSlideIn(
                index: 2,
                child: SurfaceCard(
                  radius: AppRadius.card,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      IconCircle(
                        icon: Icons.person_outline,
                        size: 64,
                        color: p.textTertiary,
                        background: p.subtle,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No patient profile linked',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Contact an administrator to link your account.',
                        style: TextStyle(fontSize: 13, color: p.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: AppSpace.md),

            // Account info
            FadeSlideIn(
              index: 5,
              child: _buildSection(context, Icons.info_outline, 'Account', [
                _InfoItem(
                  label: 'Account Status',
                  value: user?.isActive == true ? 'Active' : 'Inactive',
                  valueColor: user?.isActive == true ? p.success : p.danger,
                ),
                _InfoItem(
                  label: 'Email Verified',
                  value: user?.emailVerifiedAt != null ? 'Yes' : 'No',
                ),
                if (user?.lastLoginAt != null)
                  _InfoItem(
                    label: 'Last Login',
                    value: _formatDateTime(user!.lastLoginAt!),
                  ),
              ]),
            ),

            const SizedBox(height: AppSpace.lg),

            // Log out
            FadeSlideIn(
              index: 6,
              child: PillButton(
                variant: PillVariant.danger,
                leadingIcon: true,
                icon: Icons.logout_rounded,
                label: auth.loading ? 'Logging out...' : 'Log out',
                busy: auth.loading,
                onPressed: () => _confirmLogout(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Ask for confirmation, then end the session and return to the login screen.
  Future<void> _confirmLogout(BuildContext context) async {
    final p = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.logout_rounded, color: p.danger),
        title: const Text('Log out?'),
        content: const Text(
          'You will need to sign in again to see your medications and reminders.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: p.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    // Grab these before the await: once logout() notifies, this page's
    // context may be torn down.
    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);

    await auth.logout();

    // Profile is pushed on top of the tab shell, so the login screen the
    // shell swaps in would stay hidden underneath. Pop back to it.
    navigator.popUntil((route) => route.isFirst);
  }

  Widget _buildSection(
    BuildContext context,
    IconData icon,
    String title,
    List<_InfoItem> items,
  ) {
    final p = context.palette;
    return SurfaceCard(
      radius: AppRadius.card,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconCircle(icon: icon, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: p.borderLight),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 128,
                    child: Text(
                      items[i].label,
                      style: TextStyle(fontSize: 13, color: p.textSecondary),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      items[i].value,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: items[i].valueColor ?? p.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${months[date.month - 1]} ${date.day}, ${date.year}';
    } catch (_) {
      return dateStr;
    }
  }

  String _formatDateTime(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final hour = date.hour > 12
          ? date.hour - 12
          : (date.hour == 0 ? 12 : date.hour);
      final amPm = date.hour >= 12 ? 'PM' : 'AM';
      final min = date.minute.toString().padLeft(2, '0');
      return '${months[date.month - 1]} ${date.day}, ${date.year} $hour:$min $amPm';
    } catch (_) {
      return dateStr;
    }
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }
}

class _InfoItem {
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoItem({required this.label, required this.value, this.valueColor});
}
