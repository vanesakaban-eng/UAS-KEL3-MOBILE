import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Satu pilihan kategori pengeluaran.
///
/// [iconKey] mengikuti key `iconMap` di web (`frontend/lib/iconMap.ts`) supaya
/// ikon yang dipilih admin web tampil sama di mobile.
class CategoryOption {
  const CategoryOption({required this.name, this.iconKey});

  final String name;
  final String? iconKey;
}

/// Kategori bawaan. Dipakai hanya sebagai cadangan ketika daftar dari server
/// belum tersedia (misalnya offline atau backend lama), sehingga form tetap
/// bisa dipakai.
const defaultExpenseCategories = <CategoryOption>[
  CategoryOption(name: 'Makanan & Minuman', iconKey: 'utensils'),
  CategoryOption(name: 'Hiburan', iconKey: 'glasses'),
  CategoryOption(name: 'Pendidikan', iconKey: 'graduation-cap'),
  CategoryOption(name: 'Donasi', iconKey: 'heart'),
  CategoryOption(name: 'Pakaian', iconKey: 'shirt'),
  CategoryOption(name: 'Kebutuhan Rumah', iconKey: 'home'),
  CategoryOption(name: 'Transportasi', iconKey: 'car'),
  CategoryOption(name: 'Kecantikan', iconKey: 'sparkles'),
  CategoryOption(name: 'Liburan', iconKey: 'plane'),
  CategoryOption(name: 'Kesehatan', iconKey: 'bed'),
  CategoryOption(name: 'Belanja', iconKey: 'shopping-bag'),
  CategoryOption(name: 'Hewan Peliharaan', iconKey: 'paw-print'),
];

/// Padanan `lucide-react` untuk seluruh key yang tersedia di `iconMap` web.
const _lucideByKey = <String, IconData>{
  // Key lama
  'utensils': LucideIcons.utensils,
  'car': LucideIcons.car,
  'shopping-bag': LucideIcons.shoppingBag,
  'graduation-cap': LucideIcons.graduationCap,
  'shirt': LucideIcons.shirt,
  'heart': LucideIcons.heart,
  'glasses': LucideIcons.glasses,
  'home': LucideIcons.home,
  'sparkles': LucideIcons.sparkles,
  'paw-print': LucideIcons.pawPrint,
  'plane': LucideIcons.plane,
  'bed': LucideIcons.bed,
  // Pemasukan & keuangan
  'wallet': LucideIcons.wallet,
  'banknote': LucideIcons.banknote,
  'coins': LucideIcons.coins,
  'piggy-bank': LucideIcons.piggyBank,
  'credit-card': LucideIcons.creditCard,
  'landmark': LucideIcons.landmark,
  'briefcase': LucideIcons.briefcase,
  'trending-up': LucideIcons.trendingUp,
  'gift': LucideIcons.gift,
  'receipt': LucideIcons.receipt,
  // Pengeluaran & harian
  'coffee': LucideIcons.coffee,
  'pizza': LucideIcons.pizza,
  'shopping-cart': LucideIcons.shoppingCart,
  'bus': LucideIcons.bus,
  'fuel': LucideIcons.fuel,
  'book-open': LucideIcons.bookOpen,
  'heart-handshake': LucideIcons.heartHandshake,
  'film': LucideIcons.film,
  'gamepad': LucideIcons.gamepad2,
  'music': LucideIcons.music,
  'building': LucideIcons.building2,
  'zap': LucideIcons.zap,
  'droplets': LucideIcons.droplets,
  'wifi': LucideIcons.wifi,
  'smartphone': LucideIcons.smartphone,
  'scissors': LucideIcons.scissors,
  'stethoscope': LucideIcons.stethoscope,
  'pill': LucideIcons.pill,
  'dumbbell': LucideIcons.dumbbell,
  'baby': LucideIcons.baby,
  'wrench': LucideIcons.wrench,
  'package': LucideIcons.package,
};

/// Ikon untuk key dari web. Sama seperti web: `iconMap[key] || Wallet`.
IconData lucideIconForKey(String? key) =>
    _lucideByKey[key] ?? LucideIcons.wallet;

/// Pilihan ikon untuk form "Tambah kategori" di mobile.
/// Key-nya sama persis dengan `iconMap` web agar tersimpan kompatibel.
const categoryIconKeys = <String>[
  'utensils',
  'coffee',
  'pizza',
  'car',
  'bus',
  'fuel',
  'plane',
  'shopping-bag',
  'shopping-cart',
  'graduation-cap',
  'book-open',
  'shirt',
  'heart',
  'heart-handshake',
  'glasses',
  'film',
  'gamepad',
  'music',
  'home',
  'building',
  'zap',
  'droplets',
  'wifi',
  'smartphone',
  'sparkles',
  'scissors',
  'paw-print',
  'bed',
  'stethoscope',
  'pill',
  'dumbbell',
  'baby',
  'wallet',
  'banknote',
  'coins',
  'piggy-bank',
  'credit-card',
  'landmark',
  'briefcase',
  'trending-up',
  'gift',
  'receipt',
  'wrench',
  'package',
];

/// Ikon berdasarkan nama kategori bawaan (kompatibilitas kode lama).
IconData categoryLucideIcon(String category) {
  for (final option in defaultExpenseCategories) {
    if (option.name == category) return lucideIconForKey(option.iconKey);
  }
  return LucideIcons.wallet;
}
