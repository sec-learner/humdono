import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzd;
import 'package:timezone/timezone.dart' as tz;
import '../core/alarms.dart';

class Notify {
  final _p = FlutterLocalNotificationsPlugin();
  bool ready = false;

  /// Set when the plugin could not start, so the app can say so.
  bool failed = false;
  void Function(String payload)? onTap;
  AndroidFlutterLocalNotificationsPlugin? get _a => _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    tzd.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _p.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat')),
      onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload ?? ''),
    );
    ready = true;
    final l = await _p.getNotificationAppLaunchDetails();
    if (l?.didNotificationLaunchApp == true) onTap?.call(l!.notificationResponse?.payload ?? '');
  }

  Future<bool> allowed() async => !failed && (!ready || (await _a?.areNotificationsEnabled() ?? true));
  Future<bool> exactAllowed() async => !ready || (await _a?.canScheduleExactNotifications() ?? true);
  Future<bool> ask() async => !ready || (await _a?.requestNotificationsPermission() ?? false);
  Future<void> askExact() async {
    if (ready) await _a?.requestExactAlarmsPermission();
  }

  NotificationDetails _d(bool nudge) => NotificationDetails(
        android: nudge
            ? const AndroidNotificationDetails('care', 'Daily idea', importance: Importance.defaultImportance, visibility: NotificationVisibility.private)
            : const AndroidNotificationDetails('reminder', 'Medicine, chores and dates', importance: Importance.high, priority: Priority.high, category: AndroidNotificationCategory.reminder, visibility: NotificationVisibility.private),
      );

  Future<void> _queue = Future.value();

  /// Replaces the whole schedule. Calls are queued so that two quick saves
  /// cannot interleave and leave duplicates behind.
  Future<void> replaceAll(List<Alarm> alarms) => _queue = _queue.then((_) async {
        if (!ready) return;
        await _p.cancelAllPendingNotifications();
        final mode = await exactAllowed() ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
        for (final a in alarms) {
          final nudge = a.payload.startsWith('nudge');
          await _p.zonedSchedule(
            id: a.id, title: a.title, body: a.body, payload: a.payload,
            scheduledDate: tz.TZDateTime(tz.local, a.at.year, a.at.month, a.at.day, a.at.hour, a.at.minute),
            notificationDetails: _d(nudge),
            androidScheduleMode: nudge ? AndroidScheduleMode.inexactAllowWhileIdle : mode,
            matchDateTimeComponents: switch (a.repeat) {
              Repeat.none => null,
              Repeat.daily => DateTimeComponents.time,
              Repeat.weekly => DateTimeComponents.dayOfWeekAndTime,
              Repeat.monthly => DateTimeComponents.dayOfMonthAndTime,
              Repeat.yearly => DateTimeComponents.dateAndTime,
            },
          );
        }
      }).catchError((e) => debugPrint('schedule failed: $e'));

  Future<void> test(String title, String body) async {
    if (ready) await _p.show(id: 1, title: title, body: body, notificationDetails: _d(false), payload: 'test');
  }
}
