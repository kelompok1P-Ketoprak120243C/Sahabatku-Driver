import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart'; 
import 'package:cloud_firestore/cloud_firestore.dart'; // 👈 Wajib ditambahin buat nyimpan token ke Database!

import 'firebase_options.dart';
// Sesuaikan nama import file login lu jika berbeda:
import 'welcome_driver_view.dart'; 
import 'driver_home_view.dart'; 

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  print("🔥 Notif background masuk: ${message.messageId}");
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  FirebaseMessaging messaging = FirebaseMessaging.instance;
  NotificationSettings settings = await messaging.requestPermission(
    alert: true, announcement: false, badge: true, carPlay: false, criticalAlert: false, provisional: false, sound: true, 
  );

  if (settings.authorizationStatus == AuthorizationStatus.authorized) {
    print('Mantap! Izin notif dikasih cuy.');
  }

  var androidInit = const AndroidInitializationSettings('@mipmap/ic_launcher');
  var initSettings = InitializationSettings(android: androidInit);
  // Hapus "settings:" karena flutter_local_notifications versi baru pakainya argumen posisional
  await flutterLocalNotificationsPlugin.initialize(settings: initSettings);

  await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
    alert: true, badge: true, sound: true,
  );

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print('🔥 Dapet notif pas lagi buka aplikasi!');
    RemoteNotification? notification = message.notification;
    AndroidNotification? android = message.notification?.android;

    if (notification != null && android != null) {
      int idNotif = DateTime.now().millisecondsSinceEpoch ~/ 1000;

      var androidDetails = const AndroidNotificationDetails(
        'high_importance_channel', 
        'Notifikasi Penting Sahabatku',
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        playSound: true, 
      );
      var notifDetails = NotificationDetails(android: androidDetails);

      flutterLocalNotificationsPlugin.show(
        id: idNotif,
        title: notification.title ?? 'Notifikasi Baru',
        body: notification.body ?? 'Ada pesan masuk',
        notificationDetails: notifDetails,
      );
    }
  });

  // 👇 LOGIKA BARU: OTOMATIS AMBIL & SIMPAN FCM TOKEN SAAT DRIVER LOGIN 👇
  FirebaseAuth.instance.authStateChanges().listen((User? user) async {
    if (user != null) {
      // 1. Ambil "Alamat" (FCM Token) HP Driver ini
      String? fcmToken = await messaging.getToken();
      
      if (fcmToken != null) {
        // 2. Simpan ke Firestore di tabel 'drivers'
        // Pakai SetOptions(merge: true) biar data driver lainnya gak kehapus
        await FirebaseFirestore.instance.collection('drivers').doc(user.uid).set({
          'fcmToken': fcmToken,
        }, SetOptions(merge: true));
        print("🚀 FCM Token Driver sukses diamankan ke database!");
      }

      // 3. Update otomatis kalau Token-nya direset sama Google
      messaging.onTokenRefresh.listen((newToken) async {
        await FirebaseFirestore.instance.collection('drivers').doc(user.uid).set({
          'fcmToken': newToken,
        }, SetOptions(merge: true));
      });
    }
  });
  // 👆 SELESAI LOGIKA BARU 👆

  runApp(const SahabatkuDriverApp()); 
}

class SessionManager {
  static Future<void> updateLastActive() async {
    final prefs = await SharedPreferences.getInstance();
    int sekarang = DateTime.now().millisecondsSinceEpoch;
    await prefs.setInt('last_active', sekarang);
  }

  static Future<bool> isSessionExpired() async {
    final prefs = await SharedPreferences.getInstance();
    int? lastActive = prefs.getInt('last_active');

    if (lastActive == null) return false; 

    DateTime waktuTerakhir = DateTime.fromMillisecondsSinceEpoch(lastActive);
    DateTime waktuSekarang = DateTime.now();

    int selisihHari = waktuSekarang.difference(waktuTerakhir).inDays;

    if (selisihHari >= 2) {
      return true; 
    }
    return false; 
  }
}

class SahabatkuDriverApp extends StatelessWidget {
  const SahabatkuDriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sahabatku App',
      debugShowCheckedModeBanner: false, 
      theme: ThemeData(
        primaryColor: const Color(0xFF0085FF), 
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0085FF)),
        useMaterial3: true,
      ),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasData && snapshot.data != null) {
            return DriverHomeView(driverId: snapshot.data!.uid); 
          }
          // 👇 Pastikan ini memanggil class login lu dengan benar
          return const DriverLoginView();
        },
      ), 
    );
  }
}