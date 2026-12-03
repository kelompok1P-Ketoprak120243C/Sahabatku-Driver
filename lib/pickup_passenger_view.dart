import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'driver_rating_view.dart';
import 'driver_chat_view.dart';
import 'order_canceled_driver_view.dart';
import 'config/app_secrets.dart';

class PickupPassengerView extends StatefulWidget {
  final String orderId;

  const PickupPassengerView({super.key, required this.orderId});

  @override
  State<PickupPassengerView> createState() => _PickupPassengerViewState();
}

class _PickupPassengerViewState extends State<PickupPassengerView> {
  // Palet Warna Clean Light Sahabatku Delivery
  final Color brandBlue = const Color(0xFF0085FF);
  static const Color _textPrimary = Color(0xFF1E293B);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _bgSlate = Color(0xFFF8FAFC);
  static const Color _softBlueBg = Color(0xFFF0F7FF);
  static const Color _softBlueBorder = Color(0xFFBAE6FD);
  static const Color _emeraldGreen = Color(0xFF16A34A);
  static const Color _softGreenBg = Color(0xFFECFDF5);
  static const Color _amberOrange = Color(0xFFD97706);
  static const Color _softAmberBg = Color(0xFFFEF3C7);

  int _tripStep = 0;
  GoogleMapController? _mapController;

  List<LatLng> _routeCoordinates = [];
  int _lastStepFetched = -1;

  LatLng? _driverCurrentLocation;
  Stream<DocumentSnapshot>? _orderStream;

  BitmapDescriptor? _ikonMotorCustom;
  StreamSubscription<Position>? _positionStream;
  double _arahMotor = 0.0;
  bool _cancelDialogShown = false;

  @override
  void initState() {
    super.initState();
    if (widget.orderId.isNotEmpty) {
      _orderStream = FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .snapshots();
    }
    _getDriverLocation();
    _loadIkonMotor();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    super.dispose();
  }

  String _formatRupiah(num nominal) {
    final String str = nominal.toInt().toString();
    final RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
  }

  // =========================================================
  // FUNGSI BUKA RUTE DI APLIKASI GOOGLE MAPS (MODE MOTOR)
  // =========================================================
  Future<void> _bukaNavigasiGoogleMaps({
    required double targetLat,
    required double targetLng,
  }) async {
    final Uri googleMapsUrl = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$targetLat,$targetLng&travelmode=two-wheeler',
    );

    try {
      final bool launched = await launchUrl(
        googleMapsUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tidak dapat membuka aplikasi Google Maps.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal membuka Google Maps: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<Uint8List> _getBytesFromAsset(String path, int width) async {
    ByteData data = await rootBundle.load(path);
    ui.Codec codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: width,
    );
    ui.FrameInfo fi = await codec.getNextFrame();
    return (await fi.image.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();
  }

  Future<void> _loadIkonMotor() async {
    try {
      final Uint8List markerIcon =
          await _getBytesFromAsset('assets/motor.png', 230);
      _ikonMotorCustom = BitmapDescriptor.fromBytes(markerIcon);
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint("Gagal load gambar motor: $e");
    }
  }

  Future<void> _getDriverLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    Position initialPos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    if (mounted) {
      setState(() {
        _driverCurrentLocation =
            LatLng(initialPos.latitude, initialPos.longitude);
      });
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .update({
        'driver_lat': initialPos.latitude,
        'driver_lng': initialPos.longitude,
        'arah_motor': _arahMotor,
      });
    }

    _positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).listen((Position livePos) {
      if (mounted) {
        if (_driverCurrentLocation != null) {
          _arahMotor = Geolocator.bearingBetween(
            _driverCurrentLocation!.latitude,
            _driverCurrentLocation!.longitude,
            livePos.latitude,
            livePos.longitude,
          );
        }

        setState(() {
          _driverCurrentLocation = LatLng(livePos.latitude, livePos.longitude);
        });

        FirebaseFirestore.instance
            .collection('orders')
            .doc(widget.orderId)
            .update({
          'driver_lat': livePos.latitude,
          'driver_lng': livePos.longitude,
          'arah_motor': _arahMotor,
        });

        _mapController?.animateCamera(
          CameraUpdate.newLatLng(LatLng(livePos.latitude, livePos.longitude)),
        );
      }
    });
  }

  Future<void> _fetchRoute(LatLng start, LatLng end) async {
    String googleApiKey = AppSecrets.googleMapsApiKey;
    PolylinePoints polylinePoints = PolylinePoints(apiKey: googleApiKey);

    try {
      PolylineResult result = await polylinePoints.getRouteBetweenCoordinates(
        request: PolylineRequest(
          origin: PointLatLng(start.latitude, start.longitude),
          destination: PointLatLng(end.latitude, end.longitude),
          mode: TravelMode.driving,
        ),
      );

      if (result.points.isNotEmpty) {
        List<LatLng> tempCoords = [];
        for (var point in result.points) {
          tempCoords.add(LatLng(point.latitude, point.longitude));
        }

        if (mounted) {
          setState(() {
            _routeCoordinates = tempCoords;
          });
        }
      }
    } catch (_) {}
  }

  void _recenterToDriver() {
    if (_driverCurrentLocation != null) {
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(_driverCurrentLocation!, 16.5),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.orderId.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          title: const Text(
            'Kembali',
            style: TextStyle(
              color: _textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Kembali ke Beranda'),
          ),
        ),
      );
    }

    if (_driverCurrentLocation == null) {
      return const Scaffold(
        backgroundColor: _bgSlate,
        body: _RideExecutionSkeleton(),
      );
    }

    return Scaffold(
      backgroundColor: _bgSlate,
      body: StreamBuilder<DocumentSnapshot>(
        stream: _orderStream,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState == ConnectionState.waiting) {
            return const _RideExecutionSkeleton();
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(
              child: Text(
                'Data orderan tidak ditemukan di Database.',
                style: TextStyle(
                  color: _textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }

          var dataOrder = snapshot.data!.data() as Map<String, dynamic>;
          String rawStatus =
              (dataOrder['status'] ?? '').toString().toLowerCase().trim();

          // Jika pelanggan membatalkan pesanan di tengah jalan
          if ((rawStatus == 'dibatalkan' ||
                  rawStatus == 'batal' ||
                  rawStatus == 'canceled' ||
                  rawStatus == 'cancelled') &&
              !_cancelDialogShown) {
            _cancelDialogShown = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (context) => OrderCanceledDriverView(
                    orderId: widget.orderId,
                    orderData: dataOrder, // (atau 'data' pada send_driver_execution_view.dart)
                  ),
                ),
              );
            });
          }

          // Sinkronisasi tahap perjalanan jika aplikasi dibuka ulang
          if (rawStatus == 'perjalanan' && _tripStep == 0) {
            _tripStep = 1;
          }

          String namaCustomer =
              (dataOrder['nama_customer'] ?? 'Pelanggan').toString();
          String lokasiJemput =
              (dataOrder['lokasi_jemput'] ?? 'Titik Penjemputan').toString();
          String lokasiTujuan =
              (dataOrder['lokasi_tujuan'] ?? 'Titik Tujuan').toString();
          String customerId =
              (dataOrder['customer_id'] ?? dataOrder['id_customer'] ?? '')
                  .toString();

          int hargaOrder = (dataOrder['harga'] as num?)?.toInt() ?? 0;
          int tagihanTunai =
              (dataOrder['tagihan_tunai'] as num?)?.toInt() ?? hargaOrder;
          String metodeBayar =
              (dataOrder['metode_pembayaran'] ?? 'SahabatPay').toString();
          String jarakTempuh = (dataOrder['jarak_tempuh'] ?? '').toString();
          bool isTunai = metodeBayar.toLowerCase().contains('tunai') ||
              metodeBayar.toLowerCase().contains('cash');

          double jemputLat =
              (dataOrder['titik_jemput_lat'] as num?)?.toDouble() ?? -6.3262;
          double jemputLng =
              (dataOrder['titik_jemput_lng'] as num?)?.toDouble() ?? 108.3228;
          double tujuanLat =
              (dataOrder['titik_tujuan_lat'] as num?)?.toDouble() ?? -6.3262;
          double tujuanLng =
              (dataOrder['titik_tujuan_lng'] as num?)?.toDouble() ?? 108.3228;

          double driverLat = _driverCurrentLocation!.latitude;
          double driverLng = _driverCurrentLocation!.longitude;

          LatLng currentTarget = _tripStep == 0
              ? LatLng(jemputLat, jemputLng)
              : LatLng(tujuanLat, tujuanLng);
          LatLng titikAwal = LatLng(driverLat, driverLng);
          LatLng titikAkhir = currentTarget;

          if (_lastStepFetched != _tripStep) {
            _lastStepFetched = _tripStep;
            Future.microtask(() => _fetchRoute(titikAwal, titikAkhir));
          }

          Set<Polyline> garisRute = {
            Polyline(
              polylineId: const PolylineId('rute_ojol'),
              color: brandBlue,
              width: 5,
              points: _routeCoordinates.isEmpty
                  ? [titikAwal, titikAkhir]
                  : _routeCoordinates,
              geodesic: true,
              jointType: JointType.round,
              startCap: Cap.roundCap,
              endCap: Cap.roundCap,
            ),
          };

          return Stack(
            children: [
              // 1. PETA UTAMA
              Positioned.fill(
                child: GoogleMap(
                  padding: const EdgeInsets.only(bottom: 360, top: 105),
                  polylines: garisRute,
                  initialCameraPosition: CameraPosition(
                    target: LatLng(
                      (driverLat + jemputLat) / 2,
                      (driverLng + jemputLng) / 2,
                    ),
                    zoom: 15.5,
                  ),
                  zoomControlsEnabled: false,
                  myLocationEnabled: false,
                  markers: {
                    Marker(
                      markerId: const MarkerId('titik_target'),
                      position: currentTarget,
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        _tripStep == 0
                            ? BitmapDescriptor.hueAzure
                            : BitmapDescriptor.hueRed,
                      ),
                      infoWindow: InfoWindow(
                        title: _tripStep == 0 ? 'Titik Jemput' : 'Titik Tujuan',
                      ),
                    ),
                    Marker(
                      markerId: const MarkerId('driver_pos'),
                      position: LatLng(driverLat, driverLng),
                      icon: _ikonMotorCustom ??
                          BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueOrange,
                          ),
                      infoWindow: const InfoWindow(title: 'Lokasi Anda'),
                      anchor: const Offset(0.5, 0.5),
                      rotation: _arahMotor,
                    ),
                  },
                  onMapCreated: (GoogleMapController controller) {
                    _mapController = controller;
                  },
                ),
              ),

              // 2. HEADER NAVIGASI ATAS + TOMBOL CEPAT GMAPS
              SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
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
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _tripStep == 0 ? _softBlueBg : _softGreenBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            _tripStep == 0
                                ? Icons.navigation_rounded
                                : Icons.flag_rounded,
                            color: _tripStep == 0 ? brandBlue : _emeraldGreen,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _tripStep == 0
                                          ? _softBlueBg
                                          : _softGreenBg,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      _tripStep == 0
                                          ? 'TAHAP 1 • JEMPUT'
                                          : 'TAHAP 2 • ANTAR',
                                      style: TextStyle(
                                        color: _tripStep == 0
                                            ? brandBlue
                                            : _emeraldGreen,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  if (jarakTempuh.isNotEmpty) ...[
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        '• $jarakTempuh',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: _textSecondary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _tripStep == 0 ? lokasiJemput : lokasiTujuan,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),

                        // TOMBOL PINTASAN BUKA GOOGLE MAPS
                        InkWell(
                          onTap: () => _bukaNavigasiGoogleMaps(
                            targetLat: currentTarget.latitude,
                            targetLng: currentTarget.longitude,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _softBlueBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _softBlueBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.near_me_rounded,
                                  color: brandBlue,
                                  size: 15,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'GMaps',
                                  style: TextStyle(
                                    color: brandBlue,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: _recenterToDriver,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _bgSlate,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _borderLight),
                            ),
                            child: Icon(
                              Icons.my_location_rounded,
                              color: brandBlue,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. BOTTOM SHEET PANEL KONTROL DRIVER
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    border: const Border(top: BorderSide(color: _borderLight)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.08),
                        blurRadius: 24,
                        offset: const Offset(0, -6),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCBD5E1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Baris 1: Banner Tagihan Tunai / Non-Tunai SahabatPay
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: isTunai ? _softAmberBg : _softBlueBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isTunai
                                    ? const Color(0xFFFDE68A)
                                    : _softBlueBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Row(
                                    children: [
                                      Icon(
                                        isTunai
                                            ? Icons.payments_outlined
                                            : Icons
                                                .account_balance_wallet_outlined,
                                        size: 18,
                                        color: isTunai
                                            ? _amberOrange
                                            : brandBlue,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          isTunai
                                              ? 'Tagih Tunai ke Penumpang'
                                              : 'Non-Tunai • Lunas via SahabatPay',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: isTunai
                                                ? const Color(0xFF92400E)
                                                : brandBlue,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _formatRupiah(
                                    isTunai ? tagihanTunai : hargaOrder,
                                  ),
                                  style: TextStyle(
                                    color: isTunai
                                        ? const Color(0xFF92400E)
                                        : _textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Baris 2: Profil Penumpang + Tombol Chat
                          Row(
                            children: [
                              customerId.isNotEmpty
                                  ? StreamBuilder<DocumentSnapshot>(
                                      stream: FirebaseFirestore.instance
                                          .collection('customers')
                                          .doc(customerId)
                                          .snapshots(),
                                      builder: (context, custSnap) {
                                        String profileUrl = '';
                                        if (custSnap.hasData &&
                                            custSnap.data!.exists) {
                                          var custData = custSnap.data!.data()
                                              as Map<String, dynamic>;
                                          profileUrl =
                                              (custData['profile_image'] ?? '')
                                                  .toString();
                                        }
                                        return Container(
                                          height: 50,
                                          width: 50,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: _softBlueBg,
                                            border: Border.all(
                                              color: _softBlueBorder,
                                              width: 1.8,
                                            ),
                                            image: profileUrl.isNotEmpty
                                                ? DecorationImage(
                                                    image: NetworkImage(
                                                      profileUrl,
                                                    ),
                                                    fit: BoxFit.cover,
                                                  )
                                                : null,
                                          ),
                                          child: profileUrl.isEmpty
                                              ? Icon(
                                                  Icons.person_rounded,
                                                  size: 25,
                                                  color: brandBlue,
                                                )
                                              : null,
                                        );
                                      },
                                    )
                                  : Container(
                                      height: 50,
                                      width: 50,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _softBlueBg,
                                        border: Border.all(
                                          color: _softBlueBorder,
                                          width: 1.8,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.person_rounded,
                                        size: 25,
                                        color: brandBlue,
                                      ),
                                    ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      namaCustomer,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                        color: _textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    StreamBuilder<DocumentSnapshot>(
                                      stream: customerId.isNotEmpty
                                          ? FirebaseFirestore.instance
                                              .collection('customers')
                                              .doc(customerId)
                                              .snapshots()
                                          : null,
                                      builder: (context, custSnap) {
                                        String ratingTeks = 'Penumpang Baru';
                                        if (custSnap.hasData &&
                                            custSnap.data!.exists) {
                                          var custData = custSnap.data!.data()
                                              as Map<String, dynamic>;
                                          double? ratingCust = double.tryParse(
                                            custData['rating_customer']
                                                    ?.toString() ??
                                                '',
                                          );
                                          int jumlahRating =
                                              (custData['jumlah_rating'] ??
                                                      custData['jumlah_ulasan'] ??
                                                      0 as num)
                                                  .toInt();

                                          if (ratingCust != null &&
                                              jumlahRating > 0) {
                                            ratingTeks =
                                                '${ratingCust.toStringAsFixed(1)} ($jumlahRating ulasan)';
                                          } else if ((custData['jumlah_ulasan']
                                                      as num? ??
                                                  0) >
                                              0) {
                                            int totalBintang =
                                                (custData['total_bintang']
                                                            as num?)
                                                        ?.toInt() ??
                                                    0;
                                            int jml =
                                                (custData['jumlah_ulasan']
                                                        as num)
                                                    .toInt();
                                            ratingTeks =
                                                '${(totalBintang / jml).toStringAsFixed(1)} ($jml ulasan)';
                                          }
                                        }
                                        return Row(
                                          children: [
                                            const Icon(
                                              Icons.star_rounded,
                                              color: Color(0xFFF59E0B),
                                              size: 16,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              ratingTeks,
                                              style: const TextStyle(
                                                color: _textSecondary,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => DriverChatView(
                                      orderId: widget.orderId,
                                      customerName: namaCustomer,
                                    ),
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _softBlueBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: _softBlueBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        color: brandBlue,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Chat',
                                        style: TextStyle(
                                          color: brandBlue,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Baris 3: Ringkasan Rute + Tombol Navigasi Google Maps
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _bgSlate,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _borderLight),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.radio_button_checked_rounded,
                                      color: brandBlue,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        lokasiJemput,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: _tripStep == 0
                                              ? _textPrimary
                                              : _textSecondary,
                                          fontSize: 12,
                                          fontWeight: _tripStep == 0
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_rounded,
                                      color: Color(0xFFE11D48),
                                      size: 15,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        lokasiTujuan,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: _tripStep == 1
                                              ? _textPrimary
                                              : _textSecondary,
                                          fontSize: 12,
                                          fontWeight: _tripStep == 1
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Divider(
                                    height: 1,
                                    color: _borderLight,
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _bukaNavigasiGoogleMaps(
                                    targetLat: currentTarget.latitude,
                                    targetLng: currentTarget.longitude,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.map_outlined,
                                        color: brandBlue,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          _tripStep == 0
                                              ? 'Arahkan ke Titik Jemput lewat Google Maps'
                                              : 'Arahkan ke Titik Tujuan lewat Google Maps',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: brandBlue,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.open_in_new_rounded,
                                        color: brandBlue,
                                        size: 14,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Baris 4: Tombol Aksi Utama Driver
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _tripStep == 0
                                    ? brandBlue
                                    : _emeraldGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () async {
                                if (_tripStep == 0) {
                                  await FirebaseFirestore.instance
                                      .collection('orders')
                                      .doc(widget.orderId)
                                      .update({
                                    'status': 'perjalanan',
                                    'waktu_pickup':
                                        FieldValue.serverTimestamp(),
                                  });
                                  setState(() {
                                    _routeCoordinates.clear();
                                    _tripStep = 1;
                                  });
                                  _mapController?.animateCamera(
                                    CameraUpdate.newLatLngZoom(
                                      LatLng(driverLat, driverLng),
                                      16.0,
                                    ),
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Penumpang Naik! Mengarahkan rute ke tujuan.',
                                        ),
                                      ),
                                    );
                                  }
                                } else {
                                  try {
                                    await FirebaseFirestore.instance
                                        .collection('orders')
                                        .doc(widget.orderId)
                                        .update({
                                      'status': 'selesai',
                                      'waktu_selesai':
                                          FieldValue.serverTimestamp(),
                                    });
                                    if (mounted) {
                                      Navigator.pushReplacement(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              DriverRatingView(
                                            orderId: widget.orderId,
                                            namaCustomer: namaCustomer,
                                          ),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text('Gagal: $e')),
                                      );
                                    }
                                  }
                                }
                              },
                              icon: Icon(
                                _tripStep == 0
                                    ? Icons.how_to_reg_rounded
                                    : Icons.check_circle_outline_rounded,
                                size: 20,
                              ),
                              label: Text(
                                _tripStep == 0
                                    ? 'Sudah di Titik Jemput (Mulai Antar)'
                                    : 'Selesaikan Perjalanan',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RideExecutionSkeleton extends StatefulWidget {
  const _RideExecutionSkeleton();

  @override
  State<_RideExecutionSkeleton> createState() => _RideExecutionSkeletonState();
}

class _RideExecutionSkeletonState extends State<_RideExecutionSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _box({double height = 16, double? width, double radius = 12}) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.95).animate(_ctrl),
      child: Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: _box(height: 68, radius: 18),
          ),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _box(height: 38, radius: 12),
                const SizedBox(height: 12),
                _box(height: 54, radius: 14),
                const SizedBox(height: 12),
                _box(height: 82, radius: 14),
                const SizedBox(height: 12),
                _box(height: 52, radius: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}