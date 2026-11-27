import 'package:flutter/material.dart';
import 'package:talex_platform/features/admin/data/datasources/culture_report_data_source.dart';
import 'package:talex_platform/features/admin/domain/entities/culture_organization_report.dart';
import 'package:talex_platform/features/admin/presentation/pages/admin_culture_responses_view.dart';
import 'package:talex_platform/features/admin/presentation/widgets/admin_widgets.dart';
import 'package:talex_platform/l10n/l10n.dart';

class AdminCompanyCultureView extends StatefulWidget {
  const AdminCompanyCultureView({
    super.key,
    required this.organizationId,
    required this.companyName,
  });

  final String organizationId, companyName;

  @override
  State<AdminCompanyCultureView> createState() =>
      _AdminCompanyCultureViewState();
}

class _AdminCompanyCultureViewState extends State<AdminCompanyCultureView> {
  final _source = CultureReportDataSource();
  late Future<CultureOrganizationReport> _report = _source.load();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: FutureBuilder<CultureOrganizationReport>(
        future: _report,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BackButton(onPressed: () => Navigator.pop(context)),
                  AdminErrorState(
                    message: context.l10n.cultureResponsesError,
                    onRetry: () => setState(() => _report = _source.load()),
                  ),
                ],
              ),
            );
          }
          final groups = snapshot.requireData.groups;
          final group = groups
              .where((group) => group.id == widget.organizationId)
              .firstOrNull;
          return AdminCultureResponsesView(
            group:
                group ??
                CultureOrganizationGroup(
                  id: widget.organizationId,
                  name: widget.companyName,
                  summary: CultureSummary.fromMap(const {}),
                  leads: const [],
                ),
            source: _source,
            backLabel: context.l10n.companyCultureBack,
            onBack: () => Navigator.pop(context),
          );
        },
      ),
    ),
  );
}
