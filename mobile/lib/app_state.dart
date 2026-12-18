import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data/ambulance_repository.dart';
import 'data/appointment_repository.dart';
import 'data/backend_api.dart';
import 'data/blood_repository.dart';
import 'data/call_repository.dart';
import 'data/catalog_repository.dart';
import 'data/medicine_repository.dart';
import 'data/nutrition_repository.dart';
import 'data/profile_repository.dart';
import 'data/report_repository.dart';
import 'data/sos_repository.dart';
import 'models/profile.dart';
import 'services/reminders.dart';

/// Who is signed in and their profile. The router listens to this to decide which screen to show.
class AppState extends ChangeNotifier {
  AppState() {
    if (!AppConfig.isConfigured) return;
    final db = Supabase.instance.client;
    repo = ProfileRepository(db);
    medicines = MedicineRepository(db);
    appointments = AppointmentRepository(db);
    reports = ReportRepository(db, api);
    sos = SosRepository(db);
    blood = BloodRepository(db);
    ambulance = AmbulanceRepository(db);
    nutrition = NutritionRepository(db, api);
    catalog = CatalogRepository(db, api);
    calls = CallRepository(db);
    _session = db.auth.currentSession;
    _authSub = db.auth.onAuthStateChange.listen((data) {
      final wasSignedIn = _session != null;
      _session = data.session;
      if (_session == null) {
        profile = null;
        notifyListeners();
      } else if (!wasSignedIn || data.event == AuthChangeEvent.userUpdated) {
        reloadProfile();
      }
    });
    if (_session != null) reloadProfile();
  }

  ProfileRepository? repo;
  MedicineRepository? medicines;
  AppointmentRepository? appointments;
  ReportRepository? reports;
  SosRepository? sos;
  BloodRepository? blood;
  AmbulanceRepository? ambulance;
  NutritionRepository? nutrition;
  CatalogRepository? catalog;
  CallRepository? calls;
  final api = BackendApi();
  StreamSubscription<AuthState>? _authSub;
  Session? _session;

  Profile? profile;
  bool loadingProfile = false;
  String? profileError;

  bool get configured => AppConfig.isConfigured;
  bool get signedIn => _session != null;
  User? get user => _session?.user;
  String get userId => user!.id;

  Future<void> reloadProfile() async {
    final uid = user?.id;
    if (uid == null || repo == null) return;
    loadingProfile = true;
    profileError = null;
    notifyListeners();
    try {
      profile = await repo!.fetch(uid);
    } catch (e) {
      profileError = 'Could not load your profile: $e';
    }
    loadingProfile = false;
    notifyListeners();
    if (profile?.onboarded == true) unawaited(syncReminders());
  }

  /// Re-schedules every medicine and appointment reminder on this phone from the database.
  Future<void> syncReminders() async {
    if (!signedIn || medicines == null || !Reminders.instance.supported) return;
    try {
      final meds = await medicines!.list(userId);
      final appts = await appointments!.list(userId);
      await Reminders.instance.syncAll(medicines: meds, appointments: appts);
    } catch (e) {
      debugPrint('Reminder sync failed: $e');
    }
  }

  Future<void> signOut() async {
    if (Reminders.instance.supported) {
      await Reminders.instance.syncAll(medicines: const [], appointments: const []);
    }
    await Supabase.instance.client.auth.signOut();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
