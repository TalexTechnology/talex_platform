import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talex_platform/core/auth/user_role.dart';
import 'package:talex_platform/core/utils/website_uri.dart';
import 'package:talex_platform/features/admin/domain/entities/admin_entities.dart';
import 'package:talex_platform/features/admin/presentation/widgets/admin_widgets.dart';
import 'package:talex_platform/features/admin/presentation/widgets/company_access_invites.dart';
import 'package:talex_platform/l10n/app_localizations.dart';

void main() {
  testWidgets('company access separates activated and expired invitations on a phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CompanyAccessInvites(
            detail: CompanyDetail(
              company: Company(
                id: 'company',
                name: 'Empresa de prueba',
                status: CompanyStatus.active,
                createdAt: DateTime(2026),
              ),
              accessInvites: [
                const CompanyAccessInvite(
                  email: 'activo@example.com',
                  firstName: 'Persona',
                  lastName: 'Activa',
                  role: UserRole.companyAdmin,
                  hasAccess: true,
                  codeUsed: true,
                ),
                CompanyAccessInvite(
                  email: 'pendiente@example.com',
                  firstName: 'Persona',
                  lastName: 'Pendiente',
                  role: UserRole.recruiter,
                  hasAccess: false,
                  codeUsed: false,
                  expiresAt: DateTime(2000),
                ),
                CompanyAccessInvite(
                  email: 'candidato@example.com',
                  firstName: 'Candidato',
                  lastName: '',
                  role: UserRole.respondent,
                  hasAccess: true,
                  codeUsed: false,
                  candidate: PersonEvaluation(
                    id: 'application',
                    displayName: 'Candidato',
                    companyId: 'company',
                    companyName: 'Empresa de prueba',
                    processId: 'vacancy',
                    processName: 'Vacante de prueba',
                    status: EvaluationStatus.invited,
                    updatedAt: DateTime(2026),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Acceso activado'), findsOneWidget);
    expect(find.text('Código vencido'), findsOneWidget);
    expect(find.text('Invitación aceptada'), findsOneWidget);
    expect(find.text('Vacante de prueba'), findsOneWidget);
    final resend = find.text('Reenviar código');
    expect(resend, findsOneWidget);

    await tester.tap(resend);
    await tester.pumpAndSettle();
    expect(find.textContaining('pendiente@example.com'), findsNWidgets(2));
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('company header moves its actions below the title in narrow panels', (
    tester,
  ) async {
    const actionKey = ValueKey('edit');
    const panelKey = ValueKey('panel');
    Future<void> showHeader(double width) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              key: panelKey,
              width: width,
              child: const AdminPageHeader(
                title: 'Empresa',
                subtitle: 'Perfil de empresa',
                actions: [
                  FilledButton(
                    key: actionKey,
                    onPressed: null,
                    child: Text('Editar empresa'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await showHeader(400);
    expect(
      tester.getTopLeft(find.byKey(actionKey)).dy,
      greaterThan(tester.getBottomLeft(find.text('Perfil de empresa')).dy),
    );

    await showHeader(780);
    expect(
      tester.getBottomRight(find.byKey(actionKey)).dx,
      tester.getBottomRight(find.byKey(panelKey)).dx,
    );
    expect(tester.takeException(), isNull);
  });

  test('websiteUri accepts a real site and ignores placeholder text', () {
    expect(websiteUri('talex.com.co')?.toString(), 'https://talex.com.co');
    expect(websiteUri('https://www.3ox.co'), Uri.parse('https://www.3ox.co'));
    expect(websiteUri('Sin sitio web'), isNull);
    expect(websiteUri(''), isNull);
    expect(websiteUri('hola'), isNull);
  });

  testWidgets('company identity shows logo, description and visit link together', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CompanyIdentityCard(
            company: Company(
              id: '1',
              name: 'Empresa de prueba',
              status: CompanyStatus.onboarding,
              createdAt: DateTime(2026, 9, 10),
              website: 'talex.com.co',
              description: 'Esta es una descripcion de prueba',
              city: 'Funza',
              region: 'Cundinamarca',
              country: 'Colombia',
            ),
          ),
        ),
      ),
    );

    expect(find.text('PERFIL DE EMPRESA'), findsOneWidget);
    expect(find.text('Empresa de prueba'), findsOneWidget);
    expect(find.text('Funza · Cundinamarca · Colombia'), findsOneWidget);
    expect(find.text('Esta es una descripcion de prueba'), findsOneWidget);
    expect(
      find.text('Visitar sitio web · https://talex.com.co'),
      findsOneWidget,
    );
  });

  testWidgets('placeholder website is not shown as a link', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CompanyIdentityCard(
            company: Company(
              id: '1',
              name: 'Gabriel',
              status: CompanyStatus.onboarding,
              createdAt: DateTime(2026, 9, 10),
              website: 'Sin sitio web',
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('Visitar sitio web'), findsNothing);
  });
}
