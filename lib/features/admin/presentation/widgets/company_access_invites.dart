import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:talex_platform/core/di/injection.dart';
import 'package:talex_platform/core/services/notification_service.dart';
import 'package:talex_platform/core/widgets/talex_ui.dart';
import 'package:talex_platform/features/admin/domain/entities/admin_entities.dart';
import 'package:talex_platform/features/admin/presentation/bloc/admin_bloc.dart';
import 'package:talex_platform/features/settings/presentation/widgets/settings_widgets.dart';
import 'package:talex_platform/features/talent/data/services/invite_email_service.dart';
import 'package:talex_platform/features/talent/domain/repositories/talent_repository.dart';
import 'package:talex_platform/features/talent/presentation/talent_error_message.dart';
import 'package:talex_platform/l10n/l10n.dart';

class CompanyAccessInvites extends StatefulWidget {
  const CompanyAccessInvites({super.key, required this.detail});

  final CompanyDetail detail;

  @override
  State<CompanyAccessInvites> createState() => _CompanyAccessInvitesState();
}

class _CompanyAccessInvitesState extends State<CompanyAccessInvites> {
  String? _sendingTo;

  Future<void> _resend(CompanyAccessInvite invite) async {
    if (_sendingTo != null) return;
    final l10n = context.l10n;
    final candidate = invite.candidate;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(candidate == null ? l10n.companyAccessResend : l10n.resend),
        content: Text(
          candidate == null
              ? l10n.companyAccessResendConfirm(invite.email)
              : l10n.candidateInviteResendConfirm(invite.email),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.resend),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _sendingTo != null) return;
    final company = widget.detail.company;
    final locale = Localizations.localeOf(context).languageCode;
    final notifications = getIt<NotificationService>();
    setState(() => _sendingTo = invite.email);
    try {
      final repository = getIt<TalentRepository>();
      final result = candidate != null
          ? await repository.createRespondent(
              companyId: company.id,
              vacancyId: candidate.processId,
              email: invite.email,
              documentNumber: invite.documentNumber,
              displayName: candidate.displayName,
            )
          : await repository.inviteRecruiter(
              companyId: company.id,
              email: invite.email,
              firstName: invite.firstName,
              lastName: invite.lastName,
              role: invite.role,
            );
      await result.fold(
        (failure) async =>
            notifications.error(talentErrorMessage(l10n, failure.message)),
        (credential) async {
          final service = getIt<InviteEmailService>();
          final mail = candidate != null
              ? await service.sendRespondentInvite(
                  to: invite.email,
                  firstName: candidate.displayName.split(' ').first,
                  companyName: company.name,
                  vacancyName: candidate.processName,
                  token: credential,
                  locale: locale,
                )
              : await service.sendRecruiterPin(
                  to: invite.email,
                  firstName: invite.firstName,
                  companyName: company.name,
                  pin: credential,
                  locale: locale,
                );
          mail.fold(
            (failure) =>
                notifications.error(talentErrorMessage(l10n, failure.message)),
            (_) => notifications.success(l10n.emailSent),
          );
          if (mounted) {
            context.read<AdminBloc>().add(AdminCompanyOpened(company.id));
          }
        },
      );
    } finally {
      if (mounted) setState(() => _sendingTo = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final company = widget.detail.company;
    final enabled =
        !company.archived &&
        company.status != CompanyStatus.inactive &&
        company.status != CompanyStatus.suspended;
    final invites = widget.detail.accessInvites;
    return SettingsSection(
      title: l10n.companyAccessInvites,
      description: l10n.companyAccessInvitesHelp,
      icon: Icons.mail_outline,
      child: invites.isEmpty
          ? Text(l10n.companyAccessNoInvites)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final invite in invites) ...[
                  if (invite != invites.first) const Divider(height: 24),
                  _AccessInviteRow(
                    invite: invite,
                    sending: _sendingTo == invite.email,
                    onResend: enabled && invite.canResend && _sendingTo == null
                        ? () => _resend(invite)
                        : null,
                    showResend: enabled && invite.canResend,
                  ),
                ],
              ],
            ),
    );
  }
}

class _AccessInviteRow extends StatelessWidget {
  const _AccessInviteRow({
    required this.invite,
    required this.sending,
    required this.showResend,
    required this.onResend,
  });

  final CompanyAccessInvite invite;
  final bool sending, showResend;
  final VoidCallback? onResend;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = '${invite.firstName} ${invite.lastName}'.trim();
    final candidate = invite.candidate;
    final createdAt = invite.createdAt;
    final expired = invite.expiresAt?.isAfter(DateTime.now()) == false;
    final (status, tone) = switch (invite) {
      CompanyAccessInvite(hasAccess: true) => (
        candidate == null
            ? l10n.companyAccessActivated
            : l10n.candidateInviteAccepted,
        TalexTone.green,
      ),
      CompanyAccessInvite(codeUsed: true) => (
        l10n.companyAccessUnavailable,
        TalexTone.neutral,
      ),
      _ when expired => (
        candidate == null ? l10n.companyAccessCodeExpired : l10n.statusExpired,
        TalexTone.warning,
      ),
      _ => (
        candidate == null ? l10n.companyAccessPending : l10n.statusPending,
        TalexTone.blue,
      ),
    };
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (name.isNotEmpty)
          Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(invite.email),
        if (candidate != null) Text(candidate.processName),
        if (createdAt != null)
          Text(
            DateFormat.yMMMd(
              Localizations.localeOf(context).toLanguageTag(),
            ).add_jm().format(createdAt.toLocal()),
          ),
      ],
    );
    final actions = Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TalexPill(status, tone: tone),
        if (showResend)
          OutlinedButton.icon(
            onPressed: onResend,
            icon: sending
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.forward_to_inbox_outlined, size: 18),
            label: Text(
              candidate == null ? l10n.companyAccessResend : l10n.resend,
            ),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 660
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [identity, const SizedBox(height: 8), actions],
            )
          : Row(
              children: [
                Expanded(child: identity),
                const SizedBox(width: 16),
                actions,
              ],
            ),
    );
  }
}
