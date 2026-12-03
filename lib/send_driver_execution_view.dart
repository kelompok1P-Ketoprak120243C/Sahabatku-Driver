import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'driver_chat_view.dart';
import 'driver_rating_view.dart';
import 'config/app_secrets.dart';

class SendDriverExecutionView extends StatefulWidget {
  final String orderId;

  const SendDriverExecutionView({super.key, required this.orderId});

  @override
  State<SendDriverExecutionView> createState() =>
      _SendDriverExecutionViewState();
}

class _SendDriverExecutionViewState extends State<SendDriverExecutionView> {
  static const Color _brandBlue = Color(0xFF0085FF);
  static const Color _softBlueBg = Color(0xFFF0F7FF);
  static const Color _softBlueBorder = Color(0xFFBAE6FD);
  static const Color _textPrimary = Color(0xFF1E293B);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _bgSlate = Color(0xFFF8FAFC);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _emeraldGreen = Color(0xFF16A34A);
  static const Color _softGreenBg = Color(0xFFECFDF5);
  static const Color _amberOrange = Color(0xFFD97706);
  static const Color _softAmberBg = Color(0xFFFEF3C7);

  final ImagePicker _picker = ImagePicker();
  final TextEditingController _penerimaAktualCtrl = TextEditingController();
  bool _isUploading = false;
  bool _cancelDialogShown = false;

  GoogleMapController? _mapController;
  LatLng? _driverCurrentLocation;
  StreamSubscription<Position>? _positionStream;
  BitmapDescriptor? _ikonMotorCustom;
  double _arahMotor = 0.0;

  List<LatLng> _routeCoordinates = [];
  String _lastRoutePhase = '';
  Stream<DocumentSnapshot>? _orderStream;

  @override
  void initState() {
    super.initState();
    _orderStream = FirebaseFirestore.instance
        .collection('orders')
        .doc(widget.orderId)
        .snapshots();
    _loadIkonMotor();
    _startLiveGpsTracking();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _penerimaAktualCtrl.dispose();
    super.dispose();
  }

  String _formatRupiah(num nominal) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(nominal);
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
          await _getBytesFromAsset('assets/motor.png', 220);
      _ikonMotorCustom = BitmapDescriptor.fromBytes(markerIcon);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _startLiveGpsTracking() async {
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
      if (!mounted) return;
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
    });
  }

  Future<void> _fetchRoute(LatLng start, LatLng end) async {
    const String googleApiKey = AppSecrets.googleMapsApiKey;
    PolylinePoints polylinePoints = PolylinePoints(apiKey: googleApiKey);

    try {
      PolylineResult result = await polylinePoints.getRouteBetweenCoordinates(
        request: PolylineRequest(
          origin: PointLatLng(start.latitude, start.longitude),
          destination: PointLatLng(end.latitude, end.longitude),
          mode: TravelMode.driving,
        ),
      );

      if (result.points.isNotEmpty && mounted) {
        setState(() {
          _routeCoordinates = result.points
              .map((p) => LatLng(p.latitude, p.longitude))
              .toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _ambilFotoBukti({
    required String tipeFoto,
    required String namaCustomer,
    required String defaultNamaPenerima,
  }) async {
    try {
      String penerimaAktual = defaultNamaPenerima;
      if (tipeFoto == 'dropoff') {
        _penerimaAktualCtrl.text = defaultNamaPenerima;
        final bool? lanjutFoto = await _konfirmasiNamaPenerimaModal();
        if (lanjutFoto != true) return;
        penerimaAktual = _penerimaAktualCtrl.text.trim().isEmpty
            ? defaultNamaPenerima
            : _penerimaAktualCtrl.text.trim();
      }

      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
      );

      if (photo == null) return;

      setState(() => _isUploading = true);

      String fileName = '${widget.orderId}_$tipeFoto.jpg';
      Reference ref = FirebaseStorage.instance
          .ref()
          .child('proof_of_delivery')
          .child(fileName);

      await ref.putFile(File(photo.path));
      String downloadUrl = await ref.getDownloadURL();

      if (tipeFoto == 'pickup') {
        await FirebaseFirestore.instance
            .collection('orders')
            .doc(widget.orderId)
            .update({
          'foto_pickup': downloadUrl,
          'status': 'perjalanan',
          'waktu_pickup': FieldValue.serverTimestamp(),
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Foto Bukti Jemput (POP) berhasil diunggah! Silakan antar paket ke penerima.',
              ),
              backgroundColor: _brandBlue,
            ),
          );
        }
      } else {
        await FirebaseFirestore.instance
            .collection('orders')
            .doc(widget.orderId)
            .update({
          'foto_dropoff': downloadUrl,
          'penerima_aktual': penerimaAktual,
          'status': 'selesai',
          'waktu_selesai': FieldValue.serverTimestamp(),
        });

        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => DriverRatingView(
                orderId: widget.orderId,
                namaCustomer: namaCustomer,
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengunggah foto bukti: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<bool?> _konfirmasiNamaPenerimaModal() {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Konfirmasi Penerima Paket (POD)',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pastikan nama penerima sesuai sebelum mengambil foto bukti serah terima paket.',
                style: TextStyle(fontSize: 12.5, color: _textSecondary),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _penerimaAktualCtrl,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
                decoration: InputDecoration(
                  labelText: 'Diterima Oleh (Cth: Rudi / Satpam Komplek)',
                  filled: true,
                  fillColor: _bgSlate,
                  prefixIcon: const Icon(
                    Icons.how_to_reg_rounded,
                    color: _brandBlue,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _borderLight),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _emeraldGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.camera_alt_rounded, size: 19),
                  label: const Text(
                    'Lanjut Buka Kamera POD',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSlate,
      body: StreamBuilder<DocumentSnapshot>(
        stream: _orderStream,
        builder: (context, snapshot) {
          if ((!snapshot.hasData &&
                  snapshot.connectionState == ConnectionState.waiting) ||
              _driverCurrentLocation == null) {
            return const _SendDriverSkeleton();
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(
              child: Text('Data pengiriman tidak ditemukan.'),
            );
          }

          var data = snapshot.data!.data() as Map<String, dynamic>;
          String status = (data['status'] ?? 'menuju_lokasi_jemput')
              .toString()
              .toLowerCase()
              .trim();

          if ((status == 'dibatalkan' ||
                  status == 'batal' ||
                  status == 'canceled') &&
              !_cancelDialogShown) {
            _cancelDialogShown = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Pesanan pengiriman ini telah dibatalkan.'),
                  backgroundColor: Colors.red,
                ),
              );
              Navigator.of(context).popUntil((route) => route.isFirst);
            });
          }

          final bool isDeliveryPhase =
              status == 'dalam_perjalanan' || status == 'perjalanan';

          String namaPengirim =
              (data['nama_pengirim'] ?? data['nama_customer'] ?? 'Pengirim')
                  .toString();
          String namaPenerima =
              (data['nama_penerima'] ?? 'Penerima').toString();
          String lokasiJemput =
              (data['lokasi_jemput'] ?? 'Titik Jemput Paket').toString();
          String lokasiTujuan = (data['lokasi_tujuan'] ??
                  data['lokasi_antar'] ??
                  'Tujuan Paket')
              .toString();
          String patokanJemput = (data['patokan_jemput'] ?? '').toString();
          String patokanTujuan = (data['patokan_tujuan'] ?? '').toString();
          String kategoriBarang =
              (data['kategori_barang'] ?? 'Paket').toString();
          String estimasiBerat =
              (data['estimasi_berat'] ?? 'Kecil (< 5kg)').toString();
          String instruksiKhusus = (data['instruksi_khusus'] ?? '').toString();
          String fotoPickupUrl = (data['foto_pickup'] ?? '').toString();
          String jarakTempuh = (data['jarak_tempuh'] ?? '').toString();

          int hargaOrder = (data['harga'] as num?)?.toInt() ?? 0;
          int tagihanTunai =
              (data['tagihan_tunai'] as num?)?.toInt() ?? hargaOrder;
          String metodeBayar =
              (data['metode_pembayaran'] ?? 'SahabatPay').toString();
          bool isTunai = metodeBayar.toLowerCase() == 'tunai';

          double jemputLat =
              (data['titik_jemput_lat'] as num?)?.toDouble() ?? -6.4087;
          double jemputLng =
              (data['titik_jemput_lng'] as num?)?.toDouble() ?? 108.2815;
          double tujuanLat =
              (data['titik_tujuan_lat'] as num?)?.toDouble() ?? -6.3262;
          double tujuanLng =
              (data['titik_tujuan_lng'] as num?)?.toDouble() ?? 108.3228;

          LatLng driverPos = _driverCurrentLocation!;
          LatLng targetPos = isDeliveryPhase
              ? LatLng(tujuanLat, tujuanLng)
              : LatLng(jemputLat, jemputLng);

          String currentPhaseKey = isDeliveryPhase ? 'antar' : 'jemput';
          if (_lastRoutePhase != currentPhaseKey) {
            _lastRoutePhase = currentPhaseKey;
            Future.microtask(() => _fetchRoute(driverPos, targetPos));
          }

          Set<Polyline> polylines = {
            Polyline(
              polylineId: const PolylineId('send_driver_route'),
              color: _brandBlue,
              width: 5,
              points: _routeCoordinates.isEmpty
                  ? [driverPos, targetPos]
                  : _routeCoordinates,
              geodesic: true,
              jointType: JointType.round,
            ),
          };

          return Stack(
            children: [
              // 1. LIVE GOOGLE MAPS
              Positioned.fill(
                child: GoogleMap(
                  padding: const EdgeInsets.only(bottom: 390, top: 105),
                  polylines: polylines,
                  initialCameraPosition: CameraPosition(
                    target: driverPos,
                    zoom: 15.8,
                  ),
                  zoomControlsEnabled: false,
                  myLocationEnabled: false,
                  onMapCreated: (ctrl) => _mapController = ctrl,
                  markers: {
                    Marker(
                      markerId: const MarkerId('target_send'),
                      position: targetPos,
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        isDeliveryPhase
                            ? BitmapDescriptor.hueRed
                            : BitmapDescriptor.hueAzure,
                      ),
                      infoWindow: InfoWindow(
                        title: isDeliveryPhase
                            ? 'Tujuan Paket ($namaPenerima)'
                            : 'Jemput Paket ($namaPengirim)',
                      ),
                    ),
                    Marker(
                      markerId: const MarkerId('driver_motor_send'),
                      position: driverPos,
                      icon: _ikonMotorCustom ??
                          BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueOrange,
                          ),
                      anchor: const Offset(0.5, 0.5),
                      rotation: _arahMotor,
                    ),
                  },
                ),
              ),

              // 2. HEADER NAVIGASI ATAS + TOMBOL GMAPS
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
                            color:
                                isDeliveryPhase ? _softGreenBg : _softBlueBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            isDeliveryPhase
                                ? Icons.local_shipping_rounded
                                : Icons.inventory_2_rounded,
                            color:
                                isDeliveryPhase ? _emeraldGreen : _brandBlue,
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
                                      color: isDeliveryPhase
                                          ? _softGreenBg
                                          : _softBlueBg,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      isDeliveryPhase
                                          ? 'TAHAP 2 • ANTAR PAKET'
                                          : 'TAHAP 1 • JEMPUT PAKET',
                                      style: TextStyle(
                                        color: isDeliveryPhase
                                            ? _emeraldGreen
                                            : _brandBlue,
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
                                isDeliveryPhase ? lokasiTujuan : lokasiJemput,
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
                            targetLat: targetPos.latitude,
                            targetLng: targetPos.longitude,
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
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.near_me_rounded,
                                  color: _brandBlue,
                                  size: 15,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'GMaps',
                                  style: TextStyle(
                                    color: _brandBlue,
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
                          onTap: () {
                            _mapController?.animateCamera(
                              CameraUpdate.newLatLngZoom(driverPos, 16.5),
                            );
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _bgSlate,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _borderLight),
                            ),
                            child: const Icon(
                              Icons.my_location_rounded,
                              color: _brandBlue,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. BOTTOM SHEET PANEL KURIR SAHABAT SEND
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
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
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
                          const SizedBox(height: 12),

                          // Baris 1: Status Pembayaran + Spesifikasi Paket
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
                                        size: 17,
                                        color: isTunai
                                            ? _amberOrange
                                            : _brandBlue,
                                      ),
                                      const SizedBox(width: 7),
                                      Flexible(
                                        child: Text(
                                          isTunai
                                              ? 'Tagih Tunai • $kategoriBarang ($estimasiBerat)'
                                              : 'Lunas SahabatPay • $kategoriBarang ($estimasiBerat)',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: isTunai
                                                ? const Color(0xFF92400E)
                                                : _brandBlue,
                                            fontSize: 11.5,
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
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Baris 2: Info Pengirim & Penerima + Tombol Navigasi Google Maps
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _bgSlate,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _borderLight),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.radio_button_checked_rounded,
                                      color: _brandBlue,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Pengirim: $namaPengirim • $lokasiJemput',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: !isDeliveryPhase
                                              ? _textPrimary
                                              : _textSecondary,
                                          fontWeight: !isDeliveryPhase
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    if (fotoPickupUrl.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _softGreenBg,
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                        child: const Text(
                                          'POP ✓',
                                          style: TextStyle(
                                            color: _emeraldGreen,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (patokanJemput.isNotEmpty &&
                                    !isDeliveryPhase) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 23,
                                      top: 2,
                                    ),
                                    child: Text(
                                      'Patokan Jemput: $patokanJemput',
                                      style: const TextStyle(
                                        color: _textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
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
                                        'Penerima: $namaPenerima • $lokasiTujuan',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: isDeliveryPhase
                                              ? _textPrimary
                                              : _textSecondary,
                                          fontWeight: isDeliveryPhase
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (patokanTujuan.isNotEmpty ||
                                    instruksiKhusus.isNotEmpty) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 23,
                                      top: 3,
                                    ),
                                    child: Text(
                                      [
                                        if (patokanTujuan.isNotEmpty)
                                          'Patokan: $patokanTujuan',
                                        if (instruksiKhusus.isNotEmpty)
                                          'Catatan: $instruksiKhusus',
                                      ].join(' • '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _brandBlue,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Divider(
                                    height: 1,
                                    color: _borderLight,
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _bukaNavigasiGoogleMaps(
                                    targetLat: targetPos.latitude,
                                    targetLng: targetPos.longitude,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.map_outlined,
                                        color: _brandBlue,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          isDeliveryPhase
                                              ? 'Arahkan ke Lokasi Penerima lewat Google Maps'
                                              : 'Arahkan ke Lokasi Pengirim lewat Google Maps',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: _brandBlue,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.open_in_new_rounded,
                                        color: _brandBlue,
                                        size: 14,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Baris 3: Bar Chat Pengirim + Tombol Kamera Bukti (POP / POD)
                          Row(
                            children: [
                              InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => DriverChatView(
                                        orderId: widget.orderId,
                                        customerName: namaPengirim,
                                        tipeLayanan: 'send',
                                      ),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  height: 52,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _softBlueBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: _softBlueBorder),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        color: _brandBlue,
                                        size: 19,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Chat',
                                        style: TextStyle(
                                          color: _brandBlue,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: SizedBox(
                                  height: 52,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isDeliveryPhase
                                          ? _emeraldGreen
                                          : _brandBlue,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    onPressed: _isUploading
                                        ? null
                                        : () => _ambilFotoBukti(
                                              tipeFoto: isDeliveryPhase
                                                  ? 'dropoff'
                                                  : 'pickup',
                                              namaCustomer: namaPengirim,
                                              defaultNamaPenerima: namaPenerima,
                                            ),
                                    icon: _isUploading
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.camera_alt_rounded,
                                            size: 20,
                                          ),
                                    label: Text(
                                      _isUploading
                                          ? 'Mengunggah Bukti Foto...'
                                          : isDeliveryPhase
                                              ? 'Foto Bukti Terima (POD)'
                                              : 'Foto Paket & Mulai Antar',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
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

class _SendDriverSkeleton extends StatefulWidget {
  const _SendDriverSkeleton();

  @override
  State<_SendDriverSkeleton> createState() => _SendDriverSkeletonState();
}

class _SendDriverSkeletonState extends State<_SendDriverSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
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
                _box(height: 40, radius: 12),
                const SizedBox(height: 12),
                _box(height: 95, radius: 14),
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