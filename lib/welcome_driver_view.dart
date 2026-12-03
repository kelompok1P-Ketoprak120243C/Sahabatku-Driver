import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'dart:math';
import 'driver_verification_view.dart';
import 'otp_verification_view.dart';
import 'driver_waiting_view.dart'; // <-- Import halaman status pendaftaran

class DriverLoginView extends StatefulWidget {
  const DriverLoginView({super.key});

  @override
  State<DriverLoginView> createState() => _DriverLoginViewState();
}

class _DriverLoginViewState extends State<DriverLoginView> {
  final TextEditingController _phoneController = TextEditingController();
  bool _isLoading = false;

  // --- BRAND COLORS ---
  final Color _brandBlue = const Color(0xFF0085FF);
  final Color _darkText = const Color(0xFF1E293B);
  final Color _greyText = const Color(0xFF94A3B8);
  final Color _inputBg = const Color(0xFFF8FAFC);
  final Color _dangerRed = const Color(0xFFEF4444);

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  // ==========================================
  // 🚀 FUNGSI TEMBAK WA GATEWAY FONNTE 🚀
  // ==========================================
  Future<void> _kirimOTPWhatsApp(String nomorHp, String otpCode) async {
    String tokenFonnte = "xcVFGag1b6kaakmjbofw"; 

    var request = http.MultipartRequest('POST', Uri.parse('https://api.fonnte.com/send'));
    
    String pesanWA = '*JANGAN BERIKAN KODE INI KEPADA SIAPAPUN!*\n\n'
                     'Kode OTP Login Driver Sahabatku Delivery Anda adalah: *$otpCode*\n\n'
                     '_Jika kamu tidak merasa melakukan login pada Aplikasi Sahabatku Driver, mohon abaikan pesan ini. Jangan pernah memberikan kode OTP ini kepada siapapun, termasuk kepada staff/admin Sahabatku Delivery._';

    request.fields.addAll({
      'target': nomorHp,
      'message': pesanWA,
      'countryCode': '62', 
    });

    request.headers.addAll({
      'Authorization': tokenFonnte,
    });

    await request.send();
  }

  // ==========================================
  // 🚀 LOGIKA CEK LOGIN & GENERATE OTP 🚀
  // ==========================================
  Future<void> _cekLogin() async {
    String nomorHp = _phoneController.text.trim();
    if (nomorHp.isEmpty) {
      _showSnackBar('Isi nomor HP dulu cuy!', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1. Cek di laci driver aktif (active_drivers)
      QuerySnapshot activeSearch = await FirebaseFirestore.instance
          .collection('active_drivers')
          .where('phone', isEqualTo: nomorHp)
          .get();
          
      if (activeSearch.docs.isNotEmpty) {
        // --- DRIVER AKTIF DITEMUKAN ---
        String docId = activeSearch.docs.first.id;
        String otpCode = (1000 + Random().nextInt(9000)).toString();

        await FirebaseFirestore.instance.collection('otp_requests').doc(nomorHp).set({
          'otp': otpCode,
          'created_at': FieldValue.serverTimestamp(),
        });

        await _kirimOTPWhatsApp(nomorHp, otpCode);

        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => OTPVerificationView(nomorHp: nomorHp, docId: docId)
            )
          );
        }
        return; // Selesai
      }

      // 2. Cek di laci antrean pendaftaran (pending_drivers)
      QuerySnapshot pendingSearch = await FirebaseFirestore.instance
          .collection('pending_drivers')
          .where('phone', isEqualTo: nomorHp)
          .get();
          
      if (pendingSearch.docs.isNotEmpty) {
        // --- PENDAFTAR DITEMUKAN ---
        String docId = pendingSearch.docs.first.id;
        if (mounted) {
          // Gak usah kirim OTP, langsung lempar ke halaman Status Pendaftaran
          _showSnackBar('Mengarahkan ke halaman Status Pendaftaran...');
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => DriverWaitingView(docId: docId)
            )
          );
        }
        return; // Selesai
      }

      // 3. Jika tidak ditemukan di keduanya
      _showSnackBar('Nomor tidak terdaftar! Silakan daftar Mitra dulu.', isError: true);
      
    } catch (e) {
      _showSnackBar('Gagal konek server: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(
        children: [
          Icon(isError ? Icons.warning_amber_rounded : Icons.info_outline, color: Colors.white, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(message, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
      backgroundColor: isError ? _dangerRed : _brandBlue,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: const EdgeInsets.all(16),
      elevation: 0,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // ==========================================
          // 1. ILUSTRASI BACKGROUND (BAGIAN ATAS)
          // ==========================================
          Positioned(
            top: 0, left: 0, right: 0,
            height: screenHeight * 0.45,
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xFFE0E7FF),
                image: DecorationImage(
                  image: NetworkImage('https://img.freepik.com/free-vector/delivery-service-with-mask-concept_23-2148505104.jpg'),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),

          // ==========================================
          // 2. KARTU PUTIH (BOTTOM SHEET UI)
          // ==========================================
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: screenHeight * 0.65,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -5))],
              ),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 32.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text('Masuk sebagai', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _darkText)),
                    Text('Mitra Sahabatku', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _brandBlue)),
                    const SizedBox(height: 12),
                    Text(
                      'Masukkan nomor HP yang terdaftar untuk\nmenerima kode verifikasi OTP atau cek status pendaftaran.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: _greyText, fontWeight: FontWeight.w500, height: 1.4),
                    ),
                    const SizedBox(height: 32),

                    // --- INPUT NOMOR HP ---
                    _buildTextField(
                      controller: _phoneController,
                      hintText: '081234567890',
                      icon: Icons.phone_android_rounded,
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 32),

                    // --- TOMBOL KIRIM OTP / CEK STATUS ---
                    SizedBox(
                      width: double.infinity, height: 56,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _brandBlue, foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0,
                        ),
                        onPressed: _isLoading ? null : _cekLogin,
                        child: _isLoading 
                            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text('Lanjutkan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                  SizedBox(width: 8),
                                  Icon(Icons.arrow_forward_rounded, size: 20),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // --- DIVIDER ---
                    Row(
                      children: [
                        Expanded(child: Divider(color: Colors.grey.shade200, thickness: 1.5)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text('Atau', style: TextStyle(color: _greyText, fontSize: 13)),
                        ),
                        Expanded(child: Divider(color: Colors.grey.shade200, thickness: 1.5)),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // --- TEKS DAFTAR MITRA ---
                    GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const DriverVerificationView())),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
                        decoration: BoxDecoration(
                          color: _brandBlue.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          'Daftar Menjadi Mitra',
                          style: TextStyle(color: _brandBlue, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),
                    SizedBox(height: bottomInset > 0 ? bottomInset + 20 : 20),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // WIDGET KUSTOM: TEXTFIELD SQUIRCLE STYLE
  // ==========================================
  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: TextStyle(color: _darkText, fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: 1.5),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(color: _greyText, fontWeight: FontWeight.normal, letterSpacing: 0),
        prefixIcon: Icon(icon, color: _greyText, size: 22),
        filled: true,
        fillColor: _inputBg,
        contentPadding: const EdgeInsets.symmetric(vertical: 18),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: _brandBlue, width: 1.5)),
      ),
    );
  }
}