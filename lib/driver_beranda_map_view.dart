import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl/intl.dart';

import 'incoming_order_view.dart';
import 'pickup_passenger_view.dart';
import 'send_driver_execution_view.dart';
import 'welcome_driver_view.dart';
import 'driver_face_verification_view.dart';

class DriverBerandaMapView extends StatefulWidget {
  final String driverId;

  const DriverBerandaMapView({super.key, required this.driverId});

  @override
  State<DriverBerandaMapView> createState() => _DriverBerandaMapViewState();
}

class _DriverBerandaMapViewState extends State<DriverBerandaMapView>
    with TickerProviderStateMixin {
  // Palet Warna Clean Light Sahabatku Delivery (Bebas Hijau Jadul)
  static const Color _brandBlue = Color(0xFF0085FF);
  static const Color _softBlueBg = Color(0xFFF0F7FF);
  static const Color _softBlueBorder = Color(0xFFBAE6FD);
  static const Color _textPrimary = Color(0xFF1E293B);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _bgSlate = Color(0xFFF8FAFC);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _dangerRed = Color(0xFFE11D48);
  static const Color _amberOrange = Color(0xFFD97706);

  final MapController _flutterMapController = MapController();

  bool isOnline = false;
  bool _isRestoringState = false;
  bool _isFaceVerifiedToday = false;

  StreamSubscription<Position>? _positionStream;
  StreamSubscription<QuerySnapshot>? _orderSubscription;
  LatLng _currentPosition = const LatLng(-6.4735, 108.3142);
  double _currentHeading = 0.0;

  late final Stream<DocumentSnapshot> _driverDocStream;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _driverDocStream = FirebaseFirestore.instance
        .collection('active_drivers')
        .doc(widget.driverId)
        .snapshots();

    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1600),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _initDriverSessionAndResume();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _orderSubscription?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  String _formatRupiah(num nominal) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(nominal);
  }

  Future<void> _initDriverSessionAndResume() async {
    // 1. Simpan driverId di SharedPreferences agar saat aplikasi ke-close tidak minta OTP lagi
    await SessionManager.saveActiveDriverSession(widget.driverId);

    // 2. Cek apakah hari ini sudah verifikasi wajah
    final bool verifiedToday =
        await SessionManager.isFaceVerifiedToday(widget.driverId);
    if (mounted) {
      setState(() => _isFaceVerifiedToday = verifiedToday);
    }

    // 3. Cek apakah ada orderan yang sedang berjalan (Ride / Send / Food)
    final bool hasOngoingOrder = await _cekOrderanGantung();
    if (hasOngoingOrder) return;

    // 4. Cek apakah status terakhir driver di Firestore adalah Online (Auto-Resume)
    try {
      final doc = await FirebaseFirestore.instance
          .collection('active_drivers')
          .doc(widget.driverId)
          .get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        final bool wasOnline = data['is_online'] == true;
        if (wasOnline && mounted) {
          await _eksekusiOnline(
            data['foto_verifikasi_narik']?.toString() ??
                'auto_resumed_session',
            showToast: false,
          );
        }
      }
    } catch (_) {}
  }

  Future<bool> _cekOrderanGantung() async {
    try {
      var snapshot = await FirebaseFirestore.instance
          .collection('orders')
          .where('id_driver', isEqualTo: widget.driverId)
          .where(
            'status',
            whereIn: [
              'diterima',
              'menuju_jemput',
              'menuju_lokasi_jemput',
              'di_jemput',
              'perjalanan',
              'dalam_perjalanan',
            ],
          )
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty && mounted) {
        final doc = snapshot.docs.first;
        final data = doc.data();
        final String tipe = (data['tipe_layanan'] ?? data['layanan'] ?? '')
            .toString()
            .toLowerCase();

        if (tipe.contains('send') || tipe.contains('kirim')) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => SendDriverExecutionView(orderId: doc.id),
            ),
          );
        } else {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => PickupPassengerView(orderId: doc.id),
            ),
          );
        }
        return true;
      }
    } catch (e) {
      debugPrint("Gagal mengecek orderan gantung: $e");
    }
    return false;
  }

  void _handleTombolPower() async {
    if (isOnline) {
      await _matikanOnlineStatus();
      return;
    }

    setState(() => _isRestoringState = true);

    try {
      var driverDoc = await FirebaseFirestore.instance
          .collection('active_drivers')
          .doc(widget.driverId)
          .get();
      String urlFotoAsli = (driverDoc.data()?['foto_wajah'] ?? '').toString();

      // Cek apakah driver sudah verifikasi wajah hari ini (agar tidak ribet scan muka berulang-ulang)
      bool alreadyVerifiedToday =
          await SessionManager.isFaceVerifiedToday(widget.driverId);

      if (alreadyVerifiedToday) {
        await _eksekusiOnline("verified_today_cached");
        return;
      }

      if (urlFotoAsli.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Foto profil resmi belum diatur oleh Admin!'),
              backgroundColor: _dangerRed,
            ),
          );
        }
        return;
      }

      if (!mounted) return;
      bool? isFaceMatched = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) =>
              DriverFaceVerificationView(urlFotoWajah: urlFotoAsli),
        ),
      );

      if (isFaceMatched == true) {
        await SessionManager.markFaceVerifiedToday(widget.driverId);
        if (mounted) setState(() => _isFaceVerifiedToday = true);
        await _eksekusiOnline("verified_by_faceplusplus");
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verifikasi wajah dibatalkan. Radar tetap Offline.'),
            backgroundColor: _dangerRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRestoringState = false);
    }
  }

  Future<void> _eksekusiOnline(
    String fotoNarikUrl, {
    bool showToast = true,
  }) async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    FirebaseMessaging messaging = FirebaseMessaging.instance;
    await messaging.requestPermission();
    String? fcmToken = await messaging.getToken();

    if (mounted) {
      setState(() => isOnline = true);
    }

    Position initialPos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    if (mounted) {
      setState(() {
        _currentPosition = LatLng(initialPos.latitude, initialPos.longitude);
      });
    }

    await FirebaseFirestore.instance
        .collection('active_drivers')
        .doc(widget.driverId)
        .set({
      'lat': initialPos.latitude,
      'lng': initialPos.longitude,
      'is_online': true,
      'fcm_token': fcmToken,
      'foto_verifikasi_narik': fotoNarikUrl,
      'last_active': FieldValue.serverTimestamp(),
      'status': 'aktif',
    }, SetOptions(merge: true));

    _positionStream?.cancel();
    _positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).listen((Position position) {
      if (!mounted) return;
      setState(() {
        _currentPosition = LatLng(position.latitude, position.longitude);
        _currentHeading = position.heading;
      });
      FirebaseFirestore.instance
          .collection('active_drivers')
          .doc(widget.driverId)
          .set({
        'lat': position.latitude,
        'lng': position.longitude,
        'heading': position.heading,
        'last_active': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });

    _orderSubscription?.cancel();
    _orderSubscription = FirebaseFirestore.instance
        .collection('orders')
        .where('status', isEqualTo: 'mencari_driver')
        .snapshots()
        .listen((snapshot) {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          _tampilkanPopupOrderan(change.doc);
        }
      }
    });

    if (mounted && showToast) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Radar Aktif! Siap menerima pesanan pelanggan.'),
          backgroundColor: _brandBlue,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _matikanOnlineStatus() async {
    _positionStream?.cancel();
    _orderSubscription?.cancel();

    await FirebaseFirestore.instance
        .collection('active_drivers')
        .doc(widget.driverId)
        .update({
      'is_online': false,
      'last_active': FieldValue.serverTimestamp(),
    });

    if (mounted) {
      setState(() => isOnline = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Radar dimatikan. Selamat beristirahat, Mitra!'),
          backgroundColor: _textSecondary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _tampilkanPopupOrderan(DocumentSnapshot orderDoc) {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => IncomingOrderView(
          driverId: widget.driverId,
          orderDoc: orderDoc,
        ),
      ),
    );
  }

  void _recenterMap() {
    try {
      _flutterMapController.move(_currentPosition, 16.2);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _driverDocStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return const _DriverMapSkeleton();
        }

        final Map<String, dynamic> data =
            (snapshot.hasData && snapshot.data!.exists)
                ? (snapshot.data!.data() as Map<String, dynamic>)
                : {};

        final String statusAkun = (data['status'] ?? 'aktif').toString();
        final String namaDriver =
            (data['name'] ?? data['nama'] ?? 'Mitra Sahabatku').toString();
        final String platNomor =
            (data['plat'] ?? data['plat_nomor'] ?? 'E ---- XX').toString();
        final String fotoWajah = (data['foto_wajah'] ?? '').toString();
        final num saldoDompet =
            (data['saldo'] ?? data['saldo_dompet'] ?? 0) as num;
        final double ratingDriver =
            double.tryParse((data['rating'] ?? '5.0').toString()) ?? 5.0;

        if (statusAkun == 'putus_mitra' || statusAkun == 'suspend') {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(36),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFF1F2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.block_rounded,
                      color: _dangerRed,
                      size: 44,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Akun Mitra Ditangguhkan',
                    style: TextStyle(
                      color: _textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Silakan hubungi Admin Operasional Sahabatku melalui menu Pusat Bantuan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _textSecondary, fontSize: 13),
                  ),
                ],
              ),
            ),
          );
        }

        return Stack(
          children: [
            // 1. LAYER PETA UTAMA
            FlutterMap(
              mapController: _flutterMapController,
              options: MapOptions(
                initialCenter: _currentPosition,
                initialZoom: 16.0,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                  userAgentPackageName: 'com.sahabatku.driver',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentPosition,
                      width: 68,
                      height: 68,
                      child: Transform.rotate(
                        angle: _currentHeading * (math.pi / 180),
                        child: Image.asset(
                          'assets/motor.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // 2. HEADER ATAS CLEAN LIGHT SAHABATKU (PROFIL MITRA + STATUS RADAR)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderLight),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: _softBlueBg,
                            backgroundImage: fotoWajah.isNotEmpty
                                ? NetworkImage(fotoWajah)
                                : null,
                            child: fotoWajah.isEmpty
                                ? const Icon(
                                    Icons.person_rounded,
                                    color: _brandBlue,
                                    size: 22,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  namaDriver,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Text(
                                      platNomor,
                                      style: const TextStyle(
                                        color: _textSecondary,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.star_rounded,
                                      color: Color(0xFFF59E0B),
                                      size: 14,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      ratingDriver.toStringAsFixed(1),
                                      style: const TextStyle(
                                        color: _textPrimary,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // Badge Status Radar (Royal Blue vs Slate)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isOnline ? _softBlueBg : _bgSlate,
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                color: isOnline
                                    ? _softBlueBorder
                                    : _borderLight,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isOnline
                                        ? _brandBlue
                                        : const Color(0xFF94A3B8),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  isOnline ? 'RADAR AKTIF' : 'OFFLINE',
                                  style: TextStyle(
                                    color: isOnline
                                        ? _brandBlue
                                        : _textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. TOMBOL RECENTER GPS DI ATAS PANEL BAWAH
            Positioned(
              right: 16,
              bottom: 245,
              child: InkWell(
                onTap: _recenterMap,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _borderLight),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.my_location_rounded,
                    color: _brandBlue,
                    size: 20,
                  ),
                ),
              ),
            ),

            // 4. PANEL KONTROL BAWAH CLEAN LIGHT SAHABATKU (TANPA WARNA HIJAU JADUL)
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _borderLight),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.07),
                      blurRadius: 24,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Baris Status Verifikasi Wajah & Info Radar
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isOnline ? _softBlueBg : _bgSlate,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                isOnline
                                    ? Icons.radar_rounded
                                    : Icons.power_settings_new_rounded,
                                color:
                                    isOnline ? _brandBlue : _textSecondary,
                                size: 19,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isOnline
                                      ? 'Memindai Pesanan Terdekat...'
                                      : 'Radar Penerima Order Nonaktif',
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _isFaceVerifiedToday
                                      ? 'Verifikasi Wajah Aktif Hari Ini ✓'
                                      : 'Verifikasi wajah diperlukan 1x hari ini',
                                  style: TextStyle(
                                    color: _isFaceVerifiedToday
                                        ? _brandBlue
                                        : _textSecondary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Kotak Ringkasan Saldo Dompet & Info Komisi
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: _bgSlate,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _borderLight),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Saldo Dompet Mitra',
                                  style: TextStyle(
                                    color: _textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _formatRupiah(saldoDompet),
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: _borderLight,
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Bagi Hasil Mitra',
                                  style: TextStyle(
                                    color: _textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  '90% Bersih / Order',
                                  style: TextStyle(
                                    color: _brandBlue,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // TOMBOL UTAMA NYALAKAN / MATIKAN RADAR (CLEAN ROYAL BLUE / SLATE)
                    AnimatedBuilder(
                      animation: _pulseAnimation,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: isOnline ? _pulseAnimation.value : 1.0,
                          child: SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isOnline
                                    ? const Color(0xFF0F172A)
                                    : _brandBlue,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: _isRestoringState
                                  ? null
                                  : _handleTombolPower,
                              icon: _isRestoringState
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.2,
                                      ),
                                    )
                                  : Icon(
                                      isOnline
                                          ? Icons.pause_circle_outline_rounded
                                          : Icons.bolt_rounded,
                                      size: 20,
                                    ),
                              label: Text(
                                _isRestoringState
                                    ? 'Memproses Status Radar...'
                                    : isOnline
                                        ? 'Matikan Radar (Istirahat)'
                                        : 'Aktifkan Radar Penerima Order',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ============================================================================
// SESSION MANAGER PINTAR (SIMPAN SESI LOGIN & CACHE VERIFIKASI WAJAH HARIAN)
// ============================================================================
class SessionManager {
  static String _todayDateString() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static Future<void> saveActiveDriverSession(String driverId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('logged_in_driver_id', driverId);
    await prefs.setInt('last_active', DateTime.now().millisecondsSinceEpoch);
  }

  static Future<String?> getSavedDriverId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('logged_in_driver_id');
  }

  // Simpan status bahwa hari ini driver sudah lolos verifikasi wajah
  static Future<void> markFaceVerifiedToday(String driverId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'face_verified_date_$driverId',
      _todayDateString(),
    );
  }

  // Cek apakah hari ini sudah verifikasi wajah (Jika sudah, tidak perlu scan muka lagi!)
  static Future<bool> isFaceVerifiedToday(String driverId) async {
    final prefs = await SharedPreferences.getInstance();
    final String? savedDate = prefs.getString('face_verified_date_$driverId');
    return savedDate == _todayDateString();
  }

  static Future<void> updateLastActive() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_active', DateTime.now().millisecondsSinceEpoch);
  }

  static Future<bool> isSessionExpired() async {
    final prefs = await SharedPreferences.getInstance();
    int? lastActive = prefs.getInt('last_active');
    if (lastActive == null) return false;

    DateTime waktuTerakhir = DateTime.fromMillisecondsSinceEpoch(lastActive);
    int selisihHari = DateTime.now().difference(waktuTerakhir).inDays;
    return selisihHari >= 999;
  }
}

class _DriverMapSkeleton extends StatelessWidget {
  const _DriverMapSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF8FAFC),
      padding: const EdgeInsets.all(16),
      child: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              height: 68,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
            ),
            Container(
              height: 210,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}