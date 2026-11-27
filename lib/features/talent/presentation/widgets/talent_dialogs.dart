import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:talex_platform/core/auth/user_role.dart';
import 'package:talex_platform/core/constants/app_colors.dart';
import 'package:talex_platform/core/di/injection.dart';
import 'package:talex_platform/core/services/notification_service.dart';
import 'package:talex_platform/core/widgets/affinity_badge.dart';
import 'package:talex_platform/core/widgets/app_select_field.dart';
import 'package:talex_platform/features/talent/data/services/invite_email_service.dart';
import 'package:talex_platform/features/talent/domain/entities/talent_entities.dart';
import 'package:talex_platform/features/talent/domain/repositories/talent_repository.dart';
import 'package:talex_platform/features/talent/presentation/bloc/talent_bloc.dart';
import 'package:talex_platform/features/talent/presentation/company_options.dart';
import 'package:talex_platform/features/talent/presentation/talent_error_message.dart';
import 'package:talex_platform/l10n/l10n.dart';

Future<void> showCreateVacancyDialog(
  BuildContext context,
  String companyId, {
  CompanyProfile? company,
  Vacancy? existing,
}) async {
  final talentBloc = context.read<TalentBloc>();
  var vacancyCreated = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreateVacancyDialog(
      companyId: companyId,
      company: company,
      existing: existing,
      onCreated: () => vacancyCreated = true,
    ),
  );
  if (vacancyCreated && !talentBloc.isClosed) {
    talentBloc.add(TalentLoaded(companyId));
  }
}

class _CreateVacancyDialog extends StatefulWidget {
  const _CreateVacancyDialog({
    required this.companyId,
    required this.onCreated,
    this.company,
    this.existing,
  });
  final String companyId;
  final VoidCallback onCreated;
  final CompanyProfile? company;
  final Vacancy? existing;

  @override
  State<_CreateVacancyDialog> createState() => _CreateVacancyDialogState();
}

class _CreateVacancyDialogState extends State<_CreateVacancyDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _description = TextEditingController(text: widget.existing?.description);
  late String? _area = widget.existing?.area;
  String? _customArea;
  Vacancy? _createdVacancy;
  var _submitting = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool addCandidates}) async {
    if (_submitting) return;
    final name = _name.text.trim();
    final area = _area == VacancyAreaId.other ? _customArea?.trim() : _area;
    final l10n = context.l10n;
    final notifications = getIt<NotificationService>();
    if (name.isEmpty ||
        (_area == VacancyAreaId.other && (area ?? '').isEmpty)) {
      notifications.error(l10n.requiredField);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    final existing = widget.existing;
    final vacancy = Vacancy(
      id: existing?.id ?? '',
      companyId: widget.companyId,
      name: name,
      status: existing?.status ?? VacancyStatus.active,
      createdAt: existing?.createdAt ?? DateTime.now(),
      area: area,
      description: _description.text.trim(),
    );
    final repository = getIt<TalentRepository>();
    final result = existing == null
        ? await repository.createVacancy(vacancy)
        : (await repository.updateVacancy(vacancy)).map((_) => vacancy.id);
    if (!mounted) return;
    result.fold(
      (failure) {
        setState(() => _submitting = false);
        notifications.error(talentErrorMessage(l10n, failure.message));
      },
      (id) {
        widget.onCreated();
        if (!addCandidates) {
          Navigator.pop(context);
          return;
        }
        setState(() {
          _createdVacancy = Vacancy(
            id: id,
            companyId: vacancy.companyId,
            name: vacancy.name,
            status: vacancy.status,
            createdAt: vacancy.createdAt,
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final created = _createdVacancy;
    if (created != null) {
      return _CreateRespondentDialog(
        companyId: widget.companyId,
        companyName: widget.company?.name ?? '',
        vacancies: [created],
        fixedVacancy: true,
      );
    }
    final l10n = context.l10n;
    final catalogAreas = vacancyAreasForSector(l10n, widget.company?.sector);
    final custom = [
      for (final item in widget.company?.customAreas ?? const <String>[])
        if (catalogAreas.every(
          (option) => option.id != item && option.label != item,
        ))
          CatalogOption(item, item),
    ];
    final areas = [...catalogAreas, ...custom];
    final existing = widget.existing;
    final savedArea = existing?.area;
    if (savedArea != null && savedArea.isNotEmpty &&
        areas.every((option) => option.id != savedArea && option.label != savedArea)) {
      areas.insert(0, CatalogOption(savedArea, savedArea));
    }

    return _FormDialog(
      title: existing == null ? l10n.createVacancy : l10n.editVacancy,
      onSubmit: () => _submit(addCandidates: existing == null),
      submitLabel: existing == null ? l10n.createVacancyAndAddCandidates : l10n.saveChanges,
      secondaryLabel: existing == null ? l10n.createVacancy : null,
      onSecondarySubmit: () => _submit(addCandidates: false),
      submitting: _submitting,
      children: [
        _input(l10n.vacancyName, _name),
        AppSelectField(
          label: l10n.vacancyArea,
          value: _area,
          options: areas,
          onChanged: (value) => setState(() => _area = value),
        ),
        if (_area == VacancyAreaId.other)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              onChanged: (value) => _customArea = value,
              decoration: InputDecoration(labelText: l10n.customAreaLabel),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            l10n.vacancyAreaHint,
            style: TextStyle(
              color: AppColors.textDimmer,
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ),
        _input(l10n.description, _description, lines: 4),
      ],
    );
  }
}

Future<void> showRemoveVacancyDialog(BuildContext context, Vacancy vacancy) async {
  final bloc = context.read<TalentBloc>();
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.removeVacancy),
      content: Text(l10n.removeVacancyConfirm(vacancy.name)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.deleteAction),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final result = await getIt<TalentRepository>().removeVacancy(vacancy);
  result.fold(
    (failure) => getIt<NotificationService>().error(talentErrorMessage(l10n, failure.message)),
    (_) {
      if (!bloc.isClosed) bloc.add(TalentLoaded(vacancy.companyId));
    },
  );
}

Future<void> showCreateRespondentDialog(
  BuildContext context,
  TalentState state,
) {
  if (state.companyId == null || state.snapshot.vacancies.isEmpty) {
    return Future.value();
  }
  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: context.read<TalentBloc>(),
      child: _CreateRespondentDialog(
        companyId: state.companyId!,
        companyName: state.snapshot.profile?.name ?? '',
        vacancies: state.snapshot.vacancies,
      ),
    ),
  );
}

class _CreateRespondentDialog extends StatefulWidget {
  const _CreateRespondentDialog({
    required this.companyId,
    required this.companyName,
    required this.vacancies,
    this.fixedVacancy = false,
  });

  final String companyId, companyName;
  final List<Vacancy> vacancies;
  final bool fixedVacancy;

  @override
  State<_CreateRespondentDialog> createState() =>
      _CreateRespondentDialogState();
}

class _CreateRespondentDialogState extends State<_CreateRespondentDialog> {
  late String _vacancyId;
  final _email = TextEditingController();
  final _document = TextEditingController();
  final _name = TextEditingController();
  var _submitting = false;
  var _finished = false;
  final _addedCandidates = <String, String>{};

  Future<void> _confirmFinish() async {
    if (_submitting) return;
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.finish),
        content: Text(l10n.finishVacancyCandidatesConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.finish),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) setState(() => _finished = true);
  }

  @override
  void initState() {
    super.initState();
    _vacancyId = widget.vacancies.first.id;
  }

  @override
  void dispose() {
    _email.dispose();
    _document.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit({bool addAnother = false}) async {
    if (_submitting) return;
    final email = _email.text.trim();
    final document = _document.text.trim();
    final name = _name.text.trim();
    if (widget.fixedVacancy && !addAnother &&
        email.isEmpty && document.isEmpty && name.isEmpty) {
      await _confirmFinish();
      return;
    }
    final l10n = context.l10n;
    final notifications = getIt<NotificationService>();
    if (!email.contains('@') || document.length < 6 || name.isEmpty) {
      notifications.error(l10n.candidateDetailsRequired);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    final locale = Localizations.localeOf(context).languageCode;
    final vacancy = widget.vacancies.firstWhere(
      (item) => item.id == _vacancyId,
    );
    final result = await getIt<TalentRepository>().createRespondent(
      companyId: widget.companyId,
      vacancyId: vacancy.id,
      email: email,
      documentNumber: document,
      displayName: name,
    );
    if (!mounted) return;
    await result.fold(
      (failure) async {
        setState(() => _submitting = false);
        notifications.error(talentErrorMessage(l10n, failure.message));
      },
      (token) async {
        final mail = await getIt<InviteEmailService>().sendRespondentInvite(
          to: email,
          firstName: name.split(' ').first,
          companyName: widget.companyName,
          token: token,
          locale: locale,
          vacancyName: vacancy.name,
        );
        mail.fold(
          (failure) =>
              notifications.error(talentErrorMessage(l10n, failure.message)),
          (_) => notifications.success(l10n.emailSent),
        );
        if (!mounted) return;
        if (!widget.fixedVacancy) {
          context.read<TalentBloc>().add(TalentLoaded(widget.companyId));
          Navigator.pop(context);
          return;
        }
        setState(() {
          _addedCandidates[email.toLowerCase()] = name;
          _finished = !addAnother;
          _name.clear();
          _email.clear();
          _document.clear();
          _submitting = false;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final vacancies = widget.vacancies;
    if (_finished) {
      return AlertDialog(
        scrollable: true,
        title: Text(l10n.addedVacancyCandidates),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(vacancies.single.name),
            const SizedBox(height: 12),
            if (_addedCandidates.isEmpty) Text(l10n.noAddedVacancyCandidates),
            for (final entry in _addedCandidates.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                subtitle: Text(entry.key),
              ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
        ],
      );
    }
    return _FormDialog(
      title: widget.fixedVacancy
          ? l10n.addVacancyCandidate
          : l10n.createRespondent,
      submitLabel: widget.fixedVacancy
          ? l10n.saveAndFinish
          : l10n.createRespondent,
      onSubmit: _submit,
      secondaryLabel: widget.fixedVacancy
          ? l10n.saveAndAddAnotherCandidate
          : null,
      onSecondarySubmit: widget.fixedVacancy
          ? () => _submit(addAnother: true)
          : null,
      cancelLabel: widget.fixedVacancy ? l10n.finish : null,
      onCancel: widget.fixedVacancy ? _confirmFinish : null,
      submitting: _submitting,
      children: [
        Text(
          l10n.respondentInviteHint,
          style: TextStyle(color: AppColors.textDimmer, height: 1.4),
        ),
        const SizedBox(height: 16),
        if (widget.fixedVacancy)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              '${l10n.vacancy} · ${vacancies.single.name}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DropdownButtonFormField<String>(
              initialValue: _vacancyId,
              isExpanded: true,
              alignment: Alignment.center,
              decoration: InputDecoration(
                labelText: l10n.vacancy,
              ),
              items: vacancies
                  .map(
                    (item) => DropdownMenuItem(
                      value: item.id,
                      alignment: Alignment.center,
                      child: Text(item.name, textAlign: TextAlign.center),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _vacancyId = value);
              },
            ),
          ),
        _input(l10n.fullName, _name),
        _input(l10n.emailAddress, _email),
        _input(l10n.documentNumber, _document),
      ],
    );
  }
}

Future<void> showEditCandidateDialog(
  BuildContext context,
  TalentCandidate candidate,
) {
  final bloc = context.read<TalentBloc>();
  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: bloc,
      child: _EditCandidateDialog(
        candidate: candidate,
        vacancies: bloc.state.snapshot.vacancies,
      ),
    ),
  );
}

class _EditCandidateDialog extends StatefulWidget {
  const _EditCandidateDialog({required this.candidate, required this.vacancies});
  final TalentCandidate candidate;
  final List<Vacancy> vacancies;

  @override
  State<_EditCandidateDialog> createState() => _EditCandidateDialogState();
}

class _EditCandidateDialogState extends State<_EditCandidateDialog> {
  late final _name = TextEditingController(text: widget.candidate.displayName ?? '');
  late final _document = TextEditingController(text: widget.candidate.documentNumber);
  late String _vacancyId = widget.candidate.vacancyId;

  @override
  void dispose() {
    _name.dispose();
    _document.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty || _document.text.trim().length < 6) return;
    context.read<TalentBloc>().add(
      TalentCandidateUpdated(
        candidateId: widget.candidate.id,
        displayName: _name.text.trim(),
        documentNumber: _document.text.trim(),
        vacancyId: _vacancyId,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _FormDialog(
      title: l10n.editCandidate,
      onSubmit: _submit,
      children: [
        _input(l10n.fullName, _name),
        _input(l10n.documentNumber, _document),
        if (widget.vacancies.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DropdownButtonFormField<String>(
              initialValue: _vacancyId,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.vacancy),
              items: [
                if (widget.vacancies.every((item) => item.id != widget.candidate.vacancyId))
                  DropdownMenuItem(
                    value: widget.candidate.vacancyId,
                    child: Text(widget.candidate.vacancyName),
                  ),
                for (final item in widget.vacancies)
                  DropdownMenuItem(value: item.id, child: Text(item.name)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _vacancyId = value);
              },
            ),
          ),
        Text(
          '${l10n.emailAddress}: ${widget.candidate.email}',
          style: TextStyle(color: AppColors.textDimmer),
        ),
      ],
    );
  }
}

Future<void> showDeleteCandidateDialog(
  BuildContext context,
  TalentCandidate candidate,
) {
  final bloc = context.read<TalentBloc>();
  final l10n = context.l10n;
  final name = candidate.displayName?.trim().isNotEmpty == true
      ? candidate.displayName!
      : candidate.email;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.deleteCandidate),
      content: Text(l10n.deleteCandidateConfirm(name)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: AppColors.bg,
          ),
          onPressed: () {
            bloc.add(TalentCandidateDeleted(candidate.id));
            Navigator.pop(dialogContext);
          },
          child: Text(l10n.deleteAction),
        ),
      ],
    ),
  );
}

Future<void> showInviteRecruiterDialog(
  BuildContext context,
  String companyId, {
  String? companyName,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: context.read<TalentBloc>(),
      child: _InviteTeamDialog(companyId: companyId, companyName: companyName),
    ),
  );
}

class _InviteTeamDialog extends StatefulWidget {
  const _InviteTeamDialog({required this.companyId, this.companyName});
  final String companyId;
  final String? companyName;

  @override
  State<_InviteTeamDialog> createState() => _InviteTeamDialogState();
}

class _InviteTeamDialogState extends State<_InviteTeamDialog> {
  final _email = TextEditingController();
  final _first = TextEditingController();
  final _last = TextEditingController();
  var _role = UserRole.recruiter;
  var _submitting = false;

  @override
  void dispose() {
    _email.dispose();
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final email = _email.text.trim();
    if (!email.contains('@') || _first.text.trim().isEmpty) return;
    setState(() => _submitting = true);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final result = await getIt<TalentRepository>().inviteRecruiter(
      companyId: widget.companyId,
      email: email,
      firstName: _first.text.trim(),
      lastName: _last.text.trim(),
      role: _role,
    );
    if (!mounted) return;
    await result.fold(
      (failure) async {
        setState(() => _submitting = false);
        getIt<NotificationService>().error(talentErrorMessage(l10n, failure.message));
      },
      (pin) async {
        final mail = await getIt<InviteEmailService>().sendRecruiterPin(
          to: email,
          firstName: _first.text.trim(),
          companyName: widget.companyName ?? '',
          pin: pin,
          locale: locale,
          situation: 'company_new_user',
        );
        final notifications = getIt<NotificationService>();
        notifications.success(l10n.invitePinReady(pin));
        mail.fold(
          (failure) => notifications.error(talentErrorMessage(l10n, failure.message)),
          (_) => notifications.success(l10n.emailSent),
        );
        if (!mounted) return;
        context.read<TalentBloc>().add(TalentLoaded(widget.companyId));
        Navigator.pop(context);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _FormDialog(
      title: l10n.inviteRecruiter,
      submitLabel: l10n.inviteRecruiter,
      onSubmit: _submitting ? () {} : _submit,
      children: [
        Text(
          l10n.inviteTeamSubtitle,
          style: TextStyle(color: AppColors.textDimmer, height: 1.4),
        ),
        const SizedBox(height: 16),
        _input(l10n.firstName, _first),
        _input(l10n.lastName, _last),
        _input(l10n.emailAddress, _email),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<UserRole>(
            initialValue: _role,
            isExpanded: true,
            alignment: Alignment.center,
            decoration: InputDecoration(
              labelText: l10n.teamRole,
            ),
            items: companyInviteRoles()
                .map(
                  (role) => DropdownMenuItem(
                    value: role,
                    alignment: Alignment.center,
                    child: Text(teamRoleLabel(l10n, role), textAlign: TextAlign.center),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _role = value);
            },
          ),
        ),
        Text(
          l10n.teamRoleHint,
          style: TextStyle(color: AppColors.textDimmer, fontSize: 13, height: 1.35),
        ),
      ],
    );
  }
}

Future<void> showComparisonDialog(
  BuildContext context,
  List<TalentCandidate> candidates,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(context.l10n.compare),
      content: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: [
            DataColumn(label: Text(context.l10n.characteristic)),
            ...candidates.map(
              (item) => DataColumn(label: Text(item.displayName ?? item.email)),
            ),
          ],
          rows: [
            DataRow(
              cells: [
                DataCell(Text(context.l10n.affinityWithCompany)),
                ...candidates.map((item) => DataCell(AffinityBadge(item.companyAffinity))),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(context.l10n.close),
        ),
      ],
    ),
  );
}

class _FormDialog extends StatelessWidget {
  const _FormDialog({
    required this.title,
    required this.children,
    required this.onSubmit,
    this.submitLabel,
    this.secondaryLabel,
    this.onSecondarySubmit,
    this.cancelLabel,
    this.onCancel,
    this.submitting = false,
  });
  final String title;
  final List<Widget> children;
  final VoidCallback onSubmit;
  final String? submitLabel, secondaryLabel, cancelLabel;
  final VoidCallback? onSecondarySubmit, onCancel;
  final bool submitting;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !submitting,
    child: Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 18),
              AbsorbPointer(
                absorbing: submitting,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
              if (submitting) const LinearProgressIndicator(),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: submitting ? null : onCancel ?? () => Navigator.pop(context),
                    child: Text(cancelLabel ?? context.l10n.cancel),
                  ),
                  if (secondaryLabel != null)
                    OutlinedButton(
                      onPressed: submitting ? null : onSecondarySubmit,
                      child: Text(secondaryLabel!),
                    ),
                  FilledButton(
                    onPressed: submitting ? null : onSubmit,
                    child: Text(submitLabel ?? context.l10n.saveChanges),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _input(String label, TextEditingController controller, {int lines = 1}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        maxLines: lines,
        decoration: InputDecoration(
          labelText: label,
        ),
      ),
    );
