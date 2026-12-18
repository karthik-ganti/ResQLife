import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'app_state.dart';
import 'models/appointment.dart';
import 'models/blood.dart';
import 'models/medicine.dart';
import 'models/report.dart';
import 'modules.dart';
import 'screens/ambulance/ambulance_screen.dart';
import 'screens/ambulance/driver_screen.dart';
import 'screens/appointments/appointment_form_screen.dart';
import 'screens/appointments/appointments_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/blood/blood_request_detail_screen.dart';
import 'screens/blood/blood_request_form_screen.dart';
import 'screens/blood/blood_screen.dart';
import 'screens/calls/call_screen.dart';
import 'screens/calls/calls_screen.dart';
import 'screens/common/coming_soon_screen.dart';
import 'screens/common/loading_screen.dart';
import 'screens/common/setup_needed_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/identify/identify_screen.dart';
import 'screens/medicines/medicine_form_screen.dart';
import 'screens/medicines/medicines_screen.dart';
import 'screens/nutrition/nutrition_screen.dart';
import 'screens/profile/emergency_card_screen.dart';
import 'screens/profile/profile_form_screen.dart';
import 'screens/records/records_screen.dart';
import 'screens/records/report_detail_screen.dart';
import 'screens/sos/sos_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter buildRouter(AppState state) => GoRouter(
      initialLocation: '/',
      navigatorKey: rootNavigatorKey,
      refreshListenable: state,
      redirect: (context, route) {
        final at = route.matchedLocation;
        if (!state.configured) return at == '/setup' ? null : '/setup';
        if (!state.signedIn) return at == '/login' ? null : '/login';
        if (state.profile == null) return at == '/loading' ? null : '/loading';
        if (!state.profile!.onboarded) return at == '/onboarding' ? null : '/onboarding';
        if (at == '/login' || at == '/loading' || at == '/onboarding' || at == '/setup') return '/';
        return null;
      },
      routes: [
        GoRoute(path: '/setup', builder: (_, _) => const SetupNeededScreen()),
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(path: '/loading', builder: (_, _) => LoadingScreen(state: state)),
        GoRoute(path: '/onboarding', builder: (_, _) => ProfileFormScreen(state: state, onboarding: true)),
        GoRoute(path: '/', builder: (_, _) => HomeScreen(state: state)),
        GoRoute(path: '/profile', builder: (_, _) => ProfileFormScreen(state: state)),
        GoRoute(path: '/emergency-card', builder: (_, _) => EmergencyCardScreen(state: state)),
        GoRoute(path: '/medicines', builder: (_, _) => MedicinesScreen(state: state)),
        GoRoute(
          path: '/medicines/edit',
          builder: (_, route) => MedicineFormScreen(state: state, medicine: route.extra as Medicine?),
        ),
        GoRoute(path: '/checkups', builder: (_, _) => AppointmentsScreen(state: state)),
        GoRoute(
          path: '/checkups/edit',
          builder: (_, route) => AppointmentFormScreen(state: state, appointment: route.extra as Appointment?),
        ),
        GoRoute(path: '/records', builder: (_, _) => RecordsScreen(state: state)),
        GoRoute(
          path: '/records/view',
          builder: (_, route) => ReportDetailScreen(state: state, report: route.extra! as Report),
        ),
        GoRoute(path: '/calls', builder: (_, _) => CallsScreen(state: state)),
        GoRoute(
          path: '/call',
          builder: (_, route) => CallScreen(
            state: state,
            appointmentId: route.uri.queryParameters['appt'] ?? '',
            attempt: int.tryParse(route.uri.queryParameters['attempt'] ?? '') ?? 1,
          ),
        ),
        GoRoute(path: '/identify', builder: (_, _) => IdentifyScreen(state: state)),
        GoRoute(path: '/nutrition', builder: (_, _) => NutritionScreen(state: state)),
        GoRoute(path: '/sos', builder: (_, _) => SosScreen(state: state)),
        GoRoute(path: '/blood', builder: (_, _) => BloodScreen(state: state)),
        GoRoute(path: '/blood/new', builder: (_, _) => BloodRequestFormScreen(state: state)),
        GoRoute(
          path: '/blood/request',
          builder: (_, route) => BloodRequestDetailScreen(state: state, request: route.extra! as BloodRequest),
        ),
        GoRoute(
          path: '/ambulance',
          builder: (_, _) =>
              state.profile?.role == 'driver' ? DriverScreen(state: state) : AmbulanceScreen(state: state),
        ),
        GoRoute(
          path: '/module/:key',
          builder: (_, route) => ComingSoonScreen(module: moduleByKey(route.pathParameters['key']!)),
        ),
      ],
    );
