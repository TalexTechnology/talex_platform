import 'package:dartz/dartz.dart' show Either, Left, Right, Unit, unit;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talex_platform/core/di/injection.dart';
import 'package:talex_platform/core/error/failure.dart';
import 'package:talex_platform/core/services/notification_service.dart';
import 'package:talex_platform/features/talent/data/services/invite_email_service.dart';
import 'package:talex_platform/features/talent/domain/entities/talent_entities.dart';
import 'package:talex_platform/features/talent/domain/repositories/talent_repository.dart';
import 'package:talex_platform/features/talent/presentation/bloc/talent_bloc.dart';
import 'package:talex_platform/features/talent/presentation/widgets/talent_dialogs.dart';
import 'package:talex_platform/l10n/app_localizations.dart';

void main() {
  testWidgets('keeps the created vacancy selected across candidate saves', (
    tester,
  ) async {
    final repository = _Repository();
    final mail = _Mail();
    final bloc = TalentBloc(repository: repository);
    getIt.pushNewScope();
    getIt.registerSingleton<TalentRepository>(repository);
    getIt.registerSingleton<NotificationService>(NotificationService());
    getIt.registerSingleton<InviteEmailService>(mail);
    addTearDown(() async {
      await bloc.close();
      await getIt.popScope();
    });

    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: MaterialApp(
          locale: const Locale('es'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCreateVacancyDialog(context, 'company'),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );

    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> enterCandidate(String name, String email) async {
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), name);
      await tester.enterText(fields.at(1), email);
      await tester.enterText(fields.at(2), '123456');
    }

    await tap('Abrir');
    await tester.enterText(find.byType(TextField).first, 'Diseño');
    await tap('Crear y agregar candidatos');
    expect(find.textContaining('· Diseño'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    await enterCandidate('Ana', 'ana@example.com');
    await tap('Guardar y agregar otro');
    expect(find.text('Ana'), findsOneWidget);
    expect(mail.recipients, isEmpty);

    await tap('Guardar y agregar otro');
    expect(find.text('Ana'), findsNothing);
    expect(find.textContaining('· Diseño'), findsOneWidget);
    await enterCandidate('Luis', 'luis@example.com');
    await tap('Guardar y agregar otro');
    await tap('Guardar y finalizar');
    expect(find.text('¿Quieres finalizar sin guardar otro candidato?'), findsOneWidget);
    await tap('Cancelar');
    expect(find.text('Agregar candidato'), findsOneWidget);
    await tap('Guardar y finalizar');
    final confirm = find.widgetWithText(FilledButton, 'Finalizar');
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('Candidatos agregados'), findsOneWidget);
    expect(find.text('ana@example.com'), findsOneWidget);
    expect(find.text('luis@example.com'), findsOneWidget);
    await tap('Cerrar');

    expect(find.byType(AlertDialog), findsNothing);
    expect(repository.vacancyWrites, 1);
    expect(repository.reloads, 1);
    expect(repository.savedVacancyIds, ['new-vacancy', 'new-vacancy']);
    expect(mail.recipients, ['ana@example.com', 'luis@example.com']);
    expect(tester.takeException(), isNull);
  });
}

class _Repository implements TalentRepository {
  int vacancyWrites = 0;
  int reloads = 0;
  final savedVacancyIds = <String>[];
  var _failNextCandidate = true;

  @override
  Future<Either<Failure, String>> createVacancy(Vacancy vacancy) async {
    vacancyWrites++;
    return const Right('new-vacancy');
  }

  @override
  Future<Either<Failure, TalentSnapshot>> loadCompany(String companyId) async {
    reloads++;
    return const Right(TalentSnapshot());
  }

  @override
  Future<Either<Failure, String>> createRespondent({
    required String companyId,
    required String vacancyId,
    required String email,
    required String documentNumber,
    String? displayName,
  }) async {
    if (_failNextCandidate) {
      _failNextCandidate = false;
      return const Left(ServerFailure('errorUnexpected'));
    }
    savedVacancyIds.add(vacancyId);
    return Right(email);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Mail implements InviteEmailService {
  final recipients = <String>[];

  @override
  Future<Either<Failure, Unit>> sendRespondentInvite({
    required String to,
    required String firstName,
    required String companyName,
    required String token,
    required String locale,
    String? vacancyName,
    String? appUrl,
    String situation = 'respondent_invite',
  }) async {
    recipients.add(to);
    return const Right(unit);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
