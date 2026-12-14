import 'package:flutter_test/flutter_test.dart';
import 'package:uku_app/features/expense/receipt_text_parser.dart';

void main() {
  test('prefers the bill total over subtotal, cash, and change', () {
    final result = parseReceiptText('''
TOKO MAKMUR
Tanggal: 05/11/2026
Subtotal Rp 48.000
TOTAL BELANJA Rp 43.000
Tunai Rp 50.000
Kembali Rp 7.000
''');

    expect(result.amount, 43000);
    expect(result.date, DateTime(2026, 11, 5));
    expect(result.merchant, 'TOKO MAKMUR');
  });

  test('reads ISO date and decimal-formatted amount', () {
    final result = parseReceiptText('''
MINIMARKET
2026-11-05
Grand Total Rp 12.500,00
''');

    expect(result.amount, 12500);
    expect(result.date, DateTime(2026, 11, 5));
    expect(result.merchant, 'MINIMARKET');
  });

  test('does not invent values when a bill has no readable amount or date', () {
    final result = parseReceiptText('TOKO MAKMUR\nTerima kasih');

    expect(result.amount, isNull);
    expect(result.date, isNull);
    expect(result.merchant, 'TOKO MAKMUR');
  });

  test('reads totals written with spaces or OCR-confused zeros', () {
    final spaced = parseReceiptText('ALFAMART\n01/12/2026 10:22\nTOTAL 28 000');
    final confused = parseReceiptText('ALFAMART\nTOTAL 45.OOO');

    expect(spaced.amount, 28000);
    expect(spaced.date, DateTime(2026, 12, 1));
    expect(confused.amount, 45000);
  });

  test('reads merchant and item details below a generic receipt header', () {
    final result = parseReceiptText('''
STRUK PEMBAYARAN
ALFAMART
Tanggal: 01/12/26 10:22
1x Kopi Susu 18.000
2x Teh Tawar 10.000
TOTAL Rp 28.000
Kembali Rp 22.000
''');

    expect(result.amount, 28000);
    expect(result.date, DateTime(2026, 12, 1));
    expect(result.merchant, 'ALFAMART');
    expect(result.purpose, 'Kopi Susu, Teh Tawar');
  });

  test('reads a cafe receipt with address on the first line', () {
    final result = parseReceiptText('''
Robucca I jen Nirwana Blok D No. IA, Jl. I jen Nirwana Residence,
Bareng, Klojen, Kota Malang 082330752845
No Waktu Kasir Tipe
IJN1-261201-0064 01/12/2026 17.18
Rifa Dine In Vanesa Antrean 064
1x Cream Ceremonial Matcha 29.000
Subtotal 29.000
PB1 2.900
Terima kasih! Follow @robucca.id
''');

    expect(result.amount, 31900);
    expect(result.date, DateTime(2026, 12, 1));
    expect(result.merchant, 'Robucca I jen Nirwana');
    expect(result.purpose, 'Cream Ceremonial Matcha');
  });

  test('handles OCR text returned as one long merged line', () {
    final result = parseReceiptText(
      'Robucca I jen Nirwana Blok D No. IA, Jl. I jen Nirwana Residence, '
      'No Waktu Kasir Tipe Nama lx Double Subtota I PBI QRIS Bareng, '
      'Klojen, Kota Malang 082330752845 IJN1-261201-0064 01/12/2026 17.18 '
      'Rifa Dine In Vanesa Ant rean 064 Cream Ceremonial Matcha 29 .000 '
      '29.000 2.900 31 .900 Ter ima kasih! Follow @robucca.id',
    );

    expect(result.amount, 31900);
    expect(result.date, DateTime(2026, 12, 1));
    expect(result.merchant, 'Robucca I jen Nirwana');
    expect(result.purpose, isNotEmpty);
  });

  test('ignores receipt column headers and QRIS when filling location', () {
    final result = parseReceiptText('''
NO
Waktu
Kasir
Tipe
Nama
8lok D No. 1A, J1, Ijen Nirwana Residence
Subtotal
PB1 10%
TOTAL
Robucca Ijen Nirwana
ORIS
Bareng, Klojen, Kota Malang
1x Double Cream Ceremonial Matcha
082330752845
IJN1-261201-0064
01/12/2026 17.18
Antrean 064
Terina kas ih! Follow @robucca.id
drcbuct
Rifa
Dine In
Vanesa
29.000
29.000
2.900
Ro31.900
31.900
''');

    expect(result.amount, 31900);
    expect(result.date, DateTime(2026, 12, 1));
    expect(result.merchant, 'Robucca Ijen Nirwana');
    expect(result.purpose, 'Double Cream Ceremonial Matcha');
  });

  test('uses the address when a POS receipt has no store name', () {
    final result = parseReceiptText('''
F4
4
Subtotal
Time : 08 Dec 2026 13:56
Cashier : Kasir
Customer : A15
1 OREO CREAM
1 KOPI SUSU KOTASK
5
PPN 10%
Service Charge 5%
Rounding
Total
QRIS BCA
ASUS Vivobook
J1. Raya Langsep 2B
KOTA MALANG
F7
7
DINE-IN
Tack sa mycket
Powered by 0lsera POS
1 Guest
35,000
28,000
63,000
3,150
6,615
235
Rp 73,000
Rp 73,000
''');

    expect(result.amount, 73000);
    expect(result.date, DateTime(2026, 12, 8));
    expect(result.merchant, 'Jl. Raya Langsep 2B, KOTA MALANG');
    expect(result.purpose, 'OREO CREAM, KOPI SUSU KOTASK');
  });
}
