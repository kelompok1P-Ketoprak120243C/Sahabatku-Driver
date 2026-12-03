import 'dart:async';
import 'dart:math'; 
import 'package:flutter/material.dart';
import 'package:pinput/pinput.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http; 

import 'driver_waiting_view.dart';
import 'driver_home_view.dart';
import 'package:sahabatku_driver/config/app_secrets.dart';

class OTPVerificationView extends StatefulWidget {
  final String nomorHp;
  final String docId;

  const OTPVerificationView({super.key, required this.nomorHp, required this.docId});

  @override
  State<OTPVerificationView> createState() => _OTPVerificationViewState();
}

class _OTPVerificationViewState extends State<OTPVerificationView> with TickerProviderStateMixin {
  final TextEditingController _otpController = TextEditingController();
  
  int _otpState = 0; // 0: Idle, 1: Loading, 2: Error, 3: Success
  
  // Rate Limiting & Cooldown OTP
  Timer? _timer;
  int _start = 60; 
  int _resendAttempts = 0; 
  static const int _maxAttempts = 5; 

  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  final Color _brandBlue = const Color(0xFF0085FF);
  final Color _darkText = const Color(0xFF1E293B);
  final Color _greyText = const Color(0xFF94A3B8);
  final Color _dangerRed = const Color(0xFFEF4444);
  final Color _successGreen = const Color(0xFF10B981);

  @override
  void initState() {
    super.initState();
    _startTimer();

    _shakeController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _shakeAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 12.0), weight: 1),
      TweenSequenceItem(tween: Tween<double>(begin: 12.0, end: -12.0), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: -12.0, end: 12.0), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: 12.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut));

    _scaleController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _scaleController, curve: Curves.elasticOut));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shakeController.dispose();
    _scaleController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _startTimer() {
    const oneSec = Duration(seconds: 1);
    _timer = Timer.periodic(oneSec, (Timer timer) {
      if (_start <= 0) {
        setState(() => timer.cancel());
      } else {
        setState(() => _start--);
      }
    });
  }

  String get timerString {
    int minutes = _start ~/ 60;
    int seconds = _start % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get _maskedPhone {
    if (widget.nomorHp.length < 8) return widget.nomorHp;
    return widget.nomorHp.replaceRange(4, widget.nomorHp.length - 3, '***');
  }

  // ==========================================
  // OTP RATE LIMITING
  // ==========================================
  Future<void> _kirimUlangOTP() async {
    if (_resendAttempts >= _maxAttempts) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Batas percobaan terlampaui. Silakan coba lagi dalam 30 menit.'), 
          backgroundColor: _dangerRed,
          behavior: SnackBarBehavior.floating,
        )
      );
      setState(() {
        _start = 1800; // Block 30 Menit
      });
      _startTimer();
      return;
    }

    _resendAttempts++;
    int cooldownTime = 60 * _resendAttempts; // 1 mnt, 2 mnt, 3 mnt...

    setState(() {
      _start = cooldownTime;
      _otpState = 0; 
      _otpController.clear();
    });
    _startTimer();

    try {
      String otpBaru = (1000 + Random().nextInt(9000)).toString();

      await FirebaseFirestore.instance.collection('otp_requests').doc(widget.nomorHp).set({
        'otp': otpBaru,
        'created_at': FieldValue.serverTimestamp(),
      });

      String tokenFonnte = AppSecrets.fonnteToken;
      var request = http.MultipartRequest('POST', Uri.parse('https://api.fonnte.com/send'));
      
      String pesanWA = '*JANGAN BERIKAN KODE INI KEPADA SIAPAPUN!*\n\n'
                       'Kode OTP Login Driver Sahabatku Delivery Anda yang *BARU* adalah: *$otpBaru*\n\n'
                       '_Jika kamu tidak merasa melakukan login pada Aplikasi Sahabatku Driver, mohon abaikan pesan ini._';

      request.fields.addAll({
        'target': widget.nomorHp,
        'message': pesanWA,
        'countryCode': '62', 
      });

      request.headers.addAll({
        'Authorization': tokenFonnte,
      });

      await request.send();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kode OTP baru berhasil dikirim ke WhatsApp!'), 
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          )
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim ulang OTP: $e'), backgroundColor: Colors.red)
        );
      }
    }
  }

  Future<void> _verifikasiOTP() async {
    String pin = _otpController.text;
    if (pin.length < 4) return;

    if (_start <= 0) {
      setState(() => _otpState = 2);
      _shakeController.forward(from: 0.0).then((_) => _otpController.clear());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waktu habis! Silakan klik Kirim Ulang.'), backgroundColor: Colors.red)
      );
      return; 
    }

    setState(() => _otpState = 1); 

    try {
      DocumentSnapshot otpDoc = await FirebaseFirestore.instance.collection('otp_requests').doc(widget.nomorHp).get();
      
      if (otpDoc.exists) {
        String serverOTP = otpDoc['otp'];
        
        if (pin == serverOTP) {
          setState(() => _otpState = 3);
          _scaleController.forward(); 
          
          await FirebaseFirestore.instance.collection('otp_requests').doc(widget.nomorHp).delete();
          var cekAktif = await FirebaseFirestore.instance.collection('active_drivers').doc(widget.docId).get();
          
          await Future.delayed(const Duration(milliseconds: 1200));

          if (mounted) {
            if (cekAktif.exists) {
              Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => DriverHomeView(driverId: widget.docId)), (route) => false);
            } else {
              Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => DriverWaitingView(docId: widget.docId)), (route) => false);
            }
          }
        } else {
          setState(() => _otpState = 2); 
          _shakeController.forward(from: 0.0).then((_) {
            _otpController.clear();
          });
        }
      } else {
        setState(() => _otpState = 2);
        _shakeController.forward(from: 0.0);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sesi OTP kadaluarsa. Silakan minta kode baru.'), backgroundColor: Colors.red));
      }
    } catch (e) {
      setState(() => _otpState = 2);
      _shakeController.forward(from: 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultPinTheme = PinTheme(
      width: 68, height: 78,
      textStyle: TextStyle(fontSize: 28, color: _darkText, fontWeight: FontWeight.w700),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F6FA), 
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.transparent, width: 2),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyDecorationWith(
      color: Colors.white,
      border: Border.all(color: _brandBlue, width: 2),
      boxShadow: [BoxShadow(color: _brandBlue.withOpacity(0.15), blurRadius: 16, offset: const Offset(0, 4))],
    );

    final errorPinTheme = defaultPinTheme.copyDecorationWith(
      color: _dangerRed.withOpacity(0.05),
      border: Border.all(color: _dangerRed, width: 2),
    );

    final successPinTheme = defaultPinTheme.copyDecorationWith(
      color: _successGreen.withOpacity(0.05),
      border: Border.all(color: _successGreen, width: 2),
    );

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white, elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: _darkText), 
          onPressed: () => Navigator.pop(context)
        ),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false, 
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 20),
                    Text('Verifikasi OTP', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: _darkText, letterSpacing: -0.5)),
                    const SizedBox(height: 12),
                    
                    RichText(
                      text: TextSpan(
                        text: 'Kami telah mengirimkan kode verifikasi ke nomor WhatsApp Anda ',
                        style: TextStyle(fontSize: 15, color: _greyText, height: 1.5),
                        children: [
                          TextSpan(text: _maskedPhone, style: TextStyle(color: _darkText, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 48),
                    
                    Center(
                      child: AnimatedBuilder(
                        animation: _shakeAnimation,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(_shakeAnimation.value, 0), 
                            child: Pinput(
                              controller: _otpController,
                              length: 4,
                              defaultPinTheme: _otpState == 3 ? successPinTheme : (_otpState == 2 ? errorPinTheme : defaultPinTheme),
                              focusedPinTheme: focusedPinTheme,
                              showCursor: true,
                              autofocus: true,
                              onChanged: (value) {
                                if (_otpState == 2) setState(() => _otpState = 0); 
                              },
                            ),
                          );
                        }
                      ),
                    ),
                    const SizedBox(height: 32),

                    SizedBox(
                      height: 40,
                      child: Center(
                        child: _buildStatusWidget(),
                      ),
                    ),
                    const SizedBox(height: 24),

                    SizedBox(
                      width: double.infinity, height: 56,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _brandBlue, foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0,
                        ),
                        onPressed: (_otpController.text.length == 4 && _otpState != 1 && _otpState != 3) ? _verifikasiOTP : null,
                        child: _otpState == 1 
                            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                            : const Text('Konfirmasi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),

                    const Expanded(child: SizedBox(height: 24)), 

                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 32.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Belum menerima kode? ', style: TextStyle(color: _greyText, fontSize: 14)),
                            GestureDetector(
                              onTap: _start <= 0 ? _kirimUlangOTP : null, 
                              child: Text(
                                'Kirim Ulang',
                                style: TextStyle(
                                  color: _start <= 0 ? _brandBlue : _greyText, 
                                  fontWeight: FontWeight.bold, fontSize: 14
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusWidget() {
    if (_otpState == 0) {
      return RichText(
        text: TextSpan(
          text: _start > 0 ? 'Tunggu ' : 'Kode telah kadaluarsa',
          style: TextStyle(color: _greyText, fontSize: 14, fontWeight: FontWeight.w500),
          children: [
            if (_start > 0)
              TextSpan(text: timerString, style: TextStyle(color: _darkText, fontWeight: FontWeight.bold)),
            if (_start > 0)
              const TextSpan(text: ' untuk meminta kode baru'),
          ],
        ),
      );
    } else if (_otpState == 1) {
      return const SizedBox(); 
    } else if (_otpState == 2) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(shape: BoxShape.circle, color: _dangerRed.withOpacity(0.15)),
            child: Icon(Icons.close_rounded, color: _dangerRed, size: 16),
          ),
          const SizedBox(width: 8),
          Text('Kode salah, coba lagi', style: TextStyle(color: _dangerRed, fontWeight: FontWeight.bold, fontSize: 14)),
        ],
      );
    } else {
      return AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: _successGreen.withOpacity(0.15)),
                  child: Icon(Icons.check_rounded, color: _successGreen, size: 16),
                ),
                const SizedBox(width: 8),
                Text('Verifikasi Berhasil', style: TextStyle(color: _successGreen, fontWeight: FontWeight.bold, fontSize: 14)),
              ],
            ),
          );
        },
      );
    }
  }
}