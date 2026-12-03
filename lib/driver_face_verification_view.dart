import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import 'config/app_secrets.dart';

class DriverFaceVerificationView extends StatefulWidget {
  final String urlFotoWajah;

  const DriverFaceVerificationView({super.key, required this.urlFotoWajah});

  @override
  State<DriverFaceVerificationView> createState() => _DriverFaceVerificationViewState();
}

class _DriverFaceVerificationViewState extends State<DriverFaceVerificationView> {
  CameraController? _cameraController;
  late FaceDetector _faceDetector;
  bool _isCameraInitialized = false;
  bool _isProcessing = false;
  bool _isSuccessOverlay = false; // 👈 Variabel baru untuk trigger animasi sukses
  
  String _aiMessage = "Posisikan wajah Anda dan tahan";
  Timer? _autoScanTimer;

  @override
  void initState() {
    super.initState();
    _initCamera();
    
    final options = FaceDetectorOptions(
      enableClassification: true,
      performanceMode: FaceDetectorMode.fast,
    );
    _faceDetector = FaceDetector(options: options);
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    final frontCamera = cameras.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _cameraController = CameraController(
      frontCamera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    await _cameraController!.initialize();
    if (mounted) {
      setState(() => _isCameraInitialized = true);
      
      // Auto-scan berjalan tiap 3 detik
      _autoScanTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
        if (mounted && !_isProcessing && _isCameraInitialized && !_isSuccessOverlay) {
          _verifikasiWajahAI();
        }
      });
    }
  }

  Future<void> _cocokkanWajahKeServer(String pathFotoSelfie) async {
    setState(() {
      _aiMessage = "Mencocokkan wajah dengan database...";
    });

    try {
      String apiKey = AppSecrets.facePlusApiKey;
      String apiSecret = AppSecrets.facePlusApiSecret;
      String urlFotoDatabase = widget.urlFotoWajah;

      var request = http.MultipartRequest(
        'POST', 
        Uri.parse('https://api-us.faceplusplus.com/facepp/v3/compare')
      );

      request.fields['api_key'] = apiKey;
      request.fields['api_secret'] = apiSecret;
      request.files.add(await http.MultipartFile.fromPath('image_file1', pathFotoSelfie));
      request.fields['image_url2'] = urlFotoDatabase;

      var response = await request.send();
      var responseData = await response.stream.bytesToString();
      var result = json.decode(responseData);

      if (result['confidence'] != null) {
        double kemiripan = result['confidence']; 
        
        if (kemiripan >= 80.0) {
          _showResult(true, "Verifikasi sukses!");
        } else {
          _showResult(false, "Wajah tidak cocok ($kemiripan%)");
        }
      } else {
         String errorMsg = result['error_message'] ?? "Gagal memproses wajah.";
         _showResult(false, "Ditolak: $errorMsg");
      }
    } catch (e) {
      _showResult(false, "Gangguan server: $e");
    }
  }

  Future<void> _verifikasiWajahAI() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;

    setState(() {
      _isProcessing = true;
      _aiMessage = "AI sedang menganalisis...";
    });

    try {
      final XFile image = await _cameraController!.takePicture();
      final inputImage = InputImage.fromFilePath(image.path);
      final List<Face> faces = await _faceDetector.processImage(inputImage);

      if (faces.isEmpty) {
        _showResult(false, "Wajah tidak terdeteksi!");
      } else if (faces.length > 1) {
        _showResult(false, "Hanya boleh 1 wajah!");
      } else {
        final face = faces.first;
        final double smileProb = face.smilingProbability ?? 0.0;
        final double leftEyeOpen = face.leftEyeOpenProbability ?? 0.0;
        final double rightEyeOpen = face.rightEyeOpenProbability ?? 0.0;

        if (leftEyeOpen < 0.5 || rightEyeOpen < 0.5) {
          _showResult(false, "Harap buka mata Anda!");
        } else if (smileProb < 0.4) {
          _showResult(false, "Harap senyum ke kamera!");
        } else {
          await _cocokkanWajahKeServer(image.path);
        }
      }
    } catch (e) {
      _showResult(false, "Kesalahan AI: $e");
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showResult(bool isSuccess, String message) {
    setState(() {
      _aiMessage = message;
      if (isSuccess) {
        _isSuccessOverlay = true; // Munculkan ceklis hijau
      }
    });

    // Tampilkan snackbar merah HANYA kalau gagal
    if (!isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red, duration: const Duration(seconds: 2)),
      );
    } else {
      _autoScanTimer?.cancel(); 
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          Navigator.pop(context, true); 
        }
      });
    }
  }

  @override
  void dispose() {
    _autoScanTimer?.cancel();
    _cameraController?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1E22), // Warna background gelap elegan
      body: Stack(
        children: [
          // 1. KAMERA FULL SCREEN DENGAN OVERLAY GELAP
          if (_isCameraInitialized)
            Positioned.fill(
              child: ClipRRect(
                child: Transform.scale(
                  scale: 1.2, // Sedikit zoom biar gak kepotong di ujung
                  child: Center(child: CameraPreview(_cameraController!)),
                ),
              ),
            ),
          
          // Layer gelap biar kerasa premium
          Positioned.fill(
            child: Container(color: Colors.black.withOpacity(0.5)),
          ),

          // 2. FRAME SCANNER KOTAK [ ]
          Center(
            child: SizedBox(
              width: 280,
              height: 280,
              child: CustomPaint(
                painter: FaceScannerPainter(),
              ),
            ),
          ),

          // 3. ANIMASI CEKLIS BIRU (Muncul Pas Sukses)
          if (_isSuccessOverlay)
            Center(
              child: TweenAnimationBuilder(
                tween: Tween<double>(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 600),
                curve: Curves.elasticOut,
                builder: (context, value, child) {
                  return Transform.scale(
                    scale: value,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: const Color.fromARGB(255, 48, 139, 237).withOpacity(0.9),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: const Color.fromARGB(255, 40, 149, 237).withOpacity(0.6), blurRadius: 40, spreadRadius: 15)
                        ],
                      ),
                      child: const Icon(Icons.check_rounded, color: Colors.white, size: 64),
                    ),
                  );
                },
              ),
            ),

          // 4. HEADER CUSTOM (Tombol Back & Judul)
          Positioned(
            top: 60,
            left: 24,
            right: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), shape: BoxShape.circle),
                    child: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 32),
                const Text('Verifikasi Wajah', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(_aiMessage, style: const TextStyle(color: Colors.white70, fontSize: 16)),
              ],
            ),
          ),

          // 5. PROGRESS BAR BAWAH SEBAGAI PENGGANTI TOMBOL
          Positioned(
            bottom: 48,
            left: 40,
            right: 40,
            child: Column(
              children: [
                Text(
                  _isSuccessOverlay ? '100% Dikenali' : (_isProcessing ? 'Memproses...' : 'Menunggu Wajah...'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: _isSuccessOverlay ? 1.0 : (_isProcessing ? null : 0.0),
                    backgroundColor: Colors.white.withOpacity(0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _isSuccessOverlay ? Colors.greenAccent : const Color(0xFF0085FF),
                    ),
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// KELAS PELUKIS FRAME KOTAK CORNER [ ]
// ==========================================
class FaceScannerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    final double len = 50.0; // Panjang garis
    final double r = 24.0;   // Kelengkungan sudut

    // Kiri Atas
    canvas.drawPath(Path()..moveTo(0, len)..lineTo(0, r)..quadraticBezierTo(0, 0, r, 0)..lineTo(len, 0), paint);
    // Kanan Atas
    canvas.drawPath(Path()..moveTo(size.width - len, 0)..lineTo(size.width - r, 0)..quadraticBezierTo(size.width, 0, size.width, r)..lineTo(size.width, len), paint);
    // Kiri Bawah
    canvas.drawPath(Path()..moveTo(0, size.height - len)..lineTo(0, size.height - r)..quadraticBezierTo(0, size.height, r, size.height)..lineTo(len, size.height), paint);
    // Kanan Bawah
    canvas.drawPath(Path()..moveTo(size.width - len, size.height)..lineTo(size.width - r, size.height)..quadraticBezierTo(size.width, size.height, size.width, size.height - r)..lineTo(size.width, size.height - len), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}