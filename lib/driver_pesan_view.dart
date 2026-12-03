import 'package:flutter/material.dart';
import 'chat_cs_view.dart';

class DriverPesanView extends StatelessWidget {
  final String driverId;

  const DriverPesanView({super.key, required this.driverId});

  // Konstanta Warna
  static const Color _primaryBlue = Color(0xFF0085FF);
  static const Color _bgGrey = Color(0xFFF7F8FA);
  static const Color _cardWhite = Color(0xFFFFFFFF);
  static const Color _textPrimary = Color(0xFF1A1D26);
  static const Color _textTertiary = Color(0xFF9CA3AF);
  static const Color _dividerColor = Color(0xFFF0F1F3);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgGrey,
      appBar: AppBar(
        title: const Text(
          'Pesan & Bantuan',
          style: TextStyle(color: _textPrimary, fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -0.5),
        ),
        backgroundColor: _cardWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _dividerColor),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            decoration: BoxDecoration(
              color: _cardWhite,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 20, spreadRadius: 0, offset: const Offset(0, 4)),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => ChatCSView(driverId: driverId)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Container(
                        width: 52, height: 52,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [_primaryBlue.withOpacity(0.12), _primaryBlue.withOpacity(0.06)],
                            begin: Alignment.topLeft, end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.support_agent_rounded, color: _primaryBlue, size: 28),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Chat dengan CS', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: _textPrimary)),
                            SizedBox(height: 4),
                            Text('Bantuan darurat, kendala aplikasi, & kendala orderan', style: TextStyle(fontSize: 13, color: _textTertiary, fontWeight: FontWeight.w500, height: 1.3)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: _bgGrey, borderRadius: BorderRadius.circular(10)),
                        child: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: _textTertiary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}