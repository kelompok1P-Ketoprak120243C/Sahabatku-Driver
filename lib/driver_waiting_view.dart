import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:lottie/lottie.dart'; // 👇 1. IMPORT PACKAGE LOTTIE DI SINI 👇
import 'chat_cs_view.dart';
import 'driver_home_view.dart';

class DriverWaitingView extends StatefulWidget {
  final String docId;

  const DriverWaitingView({super.key, required this.docId});

  @override
  State<DriverWaitingView> createState() => _DriverWaitingViewState();
}

class _DriverWaitingViewState extends State<DriverWaitingView> {
  final Color brandBlue = const Color(0xFF0085FF);

  StreamSubscription<DocumentSnapshot>? _pendingSub;
  StreamSubscription<DocumentSnapshot>? _activeSub;

  String _namaCalonMitra = 'Calon Mitra';
  String _platNomor = '-';
  String _merkMotor = '-';
  String _statusVerifikasi = 'Menunggu Review';
  bool _sudahPindah = false;

  @override
  void initState() {
    super.initState();
    _pantauStatusVerifikasi();
  }

  @override
  void dispose() {
    _pendingSub?.cancel();
    _activeSub?.cancel();
    super.dispose();
  }

  void _pantauStatusVerifikasi() {
    var db = FirebaseFirestore.instance;

    _pendingSub = db
        .collection('pending_drivers')
        .doc(widget.docId)
        .snapshots()
        .listen((snapshot) {
      if (!mounted || _sudahPindah) return;

      if (snapshot.exists && snapshot.data() != null) {
        var data = snapshot.data() as Map<String, dynamic>;
        String status = (data['status'] ?? 'Menunggu Review').toString();

        setState(() {
          _namaCalonMitra = (data['name'] ?? 'Calon Mitra').toString();
          _platNomor = (data['plat'] ?? '-').toString();
          _merkMotor = (data['motor'] ?? '-').toString();
          _statusVerifikasi = status;
        });

        if (status.toLowerCase() == 'aktif' ||
            status.toLowerCase() == 'disetujui' ||
            status.toLowerCase() == 'approved') {
          _arahkanKeBerandaDriver(widget.docId);
        }
      }
    });

    _activeSub = db
        .collection('active_drivers')
        .doc(widget.docId)
        .snapshots()
        .listen((snapshot) {
      if (!mounted || _sudahPindah) return;

      if (snapshot.exists) {
        _arahkanKeBerandaDriver(widget.docId);
      }
    });
  }

  void _arahkanKeBerandaDriver(String driverId) {
    if (_sudahPindah || !mounted) return;
    _sudahPindah = true;
    _pendingSub?.cancel();
    _activeSub?.cancel();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Selamat! Akun Mitra kamu telah disetujui.'),
        backgroundColor: Colors.green,
      ),
    );

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => DriverHomeView(driverId: driverId)),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isRejected = _statusVerifikasi.toLowerCase().contains('tolak') ||
        _statusVerifikasi.toLowerCase().contains('reject');

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: const Text(
          'Status Pendaftaran',
          style: TextStyle(
            color: Color(0xFF1A1D26),
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.grey.shade200, height: 1),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(height: 16),

                      // 👇 2. GANTI ICON STATIS JADI ANIMASI LOTTIE DI SINI 👇
                      if (isRejected)
                        // Kalau ditolak, tetep tampilkan icon X merah biar tegas
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.error_outline_rounded,
                              color: Colors.red,
                              size: 40,
                            ),
                          ),
                        )
                      else
                        // Kalau masih nunggu, putar animasi Lottie dari JSON
                        Container(
                          width: 140, // Besarkan sedikit agar animasi terlihat jelas
                          height: 140,
                          decoration: BoxDecoration(
                            color: brandBlue.withOpacity(0.04), // Latar samar
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Lottie.asset(
                              'assets/verifregis.json', // Pastikan letak path ini benar!
                              width: 110,
                              height: 110,
                              fit: BoxFit.contain,
                              repeat: true, // Biar ngeloop terus
                            ),
                          ),
                        ),
                      // 👆 SELESAI GANTI LOTTIE 👆
                      
                      const SizedBox(height: 24),

                      Text(
                        isRejected
                            ? 'Verifikasi Perlu Perbaikan'
                            : 'Menunggu Verifikasi',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A1D26),
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 8),

                      Text(
                        isRejected
                            ? 'Terdapat dokumen yang belum sesuai. Silakan hubungi CS di bawah untuk informasi lebih lanjut.'
                            : 'Tim kami sedang memeriksa kelengkapan dokumenmu. Halaman ini akan otomatis berpindah saat akunmu disetujui.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.black54,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Kartu Ringkasan Data Pendaftar & Tahapan
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'NAMA PENDAFTAR',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.grey,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _namaCalonMitra,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1A1D26),
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF4F6FA),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.grey.shade300),
                                  ),
                                  child: Text(
                                    _platNomor,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Kendaraan: $_merkMotor',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Divider(height: 1, color: Colors.grey.shade200),
                            ),

                            // Tahap 1
                            _buildStepRow(
                              icon: Icons.check_circle_rounded,
                              iconColor: Colors.green,
                              title: 'Pengiriman Dokumen Wajib',
                              subtitle: 'Data KTP, SIM C, dan STNK telah diterima sistem.',
                              isActive: true,
                            ),
                            const SizedBox(height: 16),

                            // Tahap 2
                            _buildStepRow(
                              icon: isRejected
                                  ? Icons.cancel_rounded
                                  : Icons.sync_rounded,
                              iconColor: isRejected ? Colors.red : brandBlue,
                              title: 'Verifikasi Tim Operasional',
                              subtitle: isRejected
                                  ? 'Dokumen ditolak / butuh konfirmasi ulang.'
                                  : 'Sedang dalam antrean pengecekan admin.',
                              isActive: true,
                              isLoadStep: !isRejected,
                            ),
                            const SizedBox(height: 16),

                            // Tahap 3
                            _buildStepRow(
                              icon: Icons.radio_button_unchecked_rounded,
                              iconColor: Colors.grey.shade400,
                              title: 'Aktivasi Akun Mitra',
                              subtitle: 'Siap menerima orderan Sahabatku Delivery.',
                              isActive: false,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bagian Bawah: Tombol Chat Teks dengan CS + Notifikasi Pesan Masuk
              Column(
                children: [
                  const Text(
                    'Ada kendala saat pendaftaran?',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.black54,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('cs_chats')
                        .doc(widget.docId)
                        .collection('messages')
                        .where('sender', isEqualTo: 'admin')
                        .where('isRead', isEqualTo: false)
                        .snapshots(),
                    builder: (context, snapshot) {
                      int unreadCount = snapshot.data?.docs.length ?? 0;

                      return SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            side: BorderSide(color: brandBlue, width: 1.5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ChatCSView(
                                  driverId: widget.docId,
                                  userName: _namaCalonMitra,
                                  userRole: 'calon_driver',
                                  kategori: 'Kendala Pendaftaran',
                                ),
                              ),
                            );
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline_rounded,
                                color: brandBlue,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Chat Teks dengan CS',
                                style: TextStyle(
                                  color: brandBlue,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (unreadCount > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.red,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$unreadCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool isActive,
    bool isLoadStep = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isLoadStep)
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 2, right: 2),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: iconColor,
              ),
            ),
          )
        else
          Icon(icon, color: iconColor, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isActive ? const Color(0xFF1A1D26) : Colors.grey,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: isActive ? Colors.black54 : Colors.grey.shade400,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}