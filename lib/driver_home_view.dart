import 'package:flutter/material.dart';

import 'driver_beranda_map_view.dart';
import 'driver_pendapatan_view.dart';
import 'driver_pesan_view.dart';
import 'driver_profil_view.dart';

class DriverHomeView extends StatefulWidget {
  final String driverId;

  const DriverHomeView({super.key, required this.driverId});

  @override
  State<DriverHomeView> createState() => _DriverHomeViewState();
}

class _DriverHomeViewState extends State<DriverHomeView> {
  int _selectedIndex = 0;

  static const Color _primaryBlue = Color(0xFF0085FF);
  static const Color _textTertiary = Color(0xFF9CA3AF);
  static const Color _cardWhite = Color(0xFFFFFFFF);
  static const Color _dividerColor = Color(0xFFF0F1F3);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          // TAB 0: Halaman Peta, Radar, & Tombol Online
          DriverBerandaMapView(driverId: widget.driverId),

          // TAB 1: Halaman Dompet, Tarik Saldo & Riwayat Orderan
          DriverPendapatanView(driverId: widget.driverId),

          // TAB 2: Halaman Chat Bantuan CS
          DriverPesanView(driverId: widget.driverId),

          // TAB 3: Halaman Profil & Penilaian Pelanggan
          DriverProfilView(driverId: widget.driverId),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: _cardWhite,
          border: Border(
            top: BorderSide(color: _dividerColor, width: 1),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(
                  index: 0,
                  icon: Icons.explore_outlined,
                  activeIcon: Icons.explore_rounded,
                  label: 'Beranda',
                ),
                _buildNavItem(
                  index: 1,
                  icon: Icons.account_balance_wallet_outlined,
                  activeIcon: Icons.account_balance_wallet_rounded,
                  label: 'Pendapatan',
                ),
                _buildNavItem(
                  index: 2,
                  icon: Icons.chat_bubble_outline_rounded,
                  activeIcon: Icons.chat_rounded,
                  label: 'Pesan',
                ),
                _buildNavItem(
                  index: 3,
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: 'Profil',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final bool isActive = _selectedIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: EdgeInsets.symmetric(
          horizontal: isActive ? 16 : 12,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: isActive ? _primaryBlue.withOpacity(0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isActive ? activeIcon : icon,
              color: isActive ? _primaryBlue : _textTertiary,
              size: 23,
            ),
            if (isActive) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: _primaryBlue,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}