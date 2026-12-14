class ReceiptTextResult {
  const ReceiptTextResult({
    this.amount,
    this.date,
    this.merchant,
    this.purpose,
  });

  final double? amount;
  final DateTime? date;
  final String? merchant;
  final String? purpose;
}

ReceiptTextResult parseReceiptText(String text) {
  final normalized = _expandMergedText(text)
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final lines = normalized
      .split(RegExp(r'[\n]+'))
      .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((line) => line.isNotEmpty)
      .toList();

  final merchant = _parseMerchant(lines);

  return ReceiptTextResult(
    amount: _parseTotalAmount(lines),
    date: _parseDate(normalized),
    merchant: merchant,
    purpose: _parsePurpose(lines, merchant),
  );
}

final _explicitTotal = RegExp(
  r'\b(grand\s*total|net\s*total|amount\s*due|total\s*bayar|total\s*tagihan|total\s*pembayaran|jumlah\s*bayar|jumlah\s*pembayaran|total)\b',
  caseSensitive: false,
);
final _generalTotal = RegExp(
  r'\b(tagihan|jumlah|bill|tagih)\b',
  caseSensitive: false,
);
final _currencyWord = RegExp(r'\b(rp|idr)\b', caseSensitive: false);
final _keywordPosition = RegExp(
  r'\b(grand\s*total|net\s*total|amount\s*due|total|tagihan|jumlah|bayar|pembayaran)\b',
  caseSensitive: false,
);
final _amountBlocker = RegExp(
  r'\b(kembali|change|diskon|discount|tunai|cash)\b',
  caseSensitive: false,
);
final _excludedAmountLine = RegExp(
  r'\b(total\s*item|total\s*barang|total\s*qty|kembali|change|diskon|discount|pajak|tax|ppn|pb1|service\s*charge|meja|table|no\.?|telp|phone|hp|jam|waktu)\b',
  caseSensitive: false,
);
final _brandKeywords = RegExp(
  r'\b(alfamart|indomaret|alfamid|mini\s*market|minimarket|swalayan|supermarket|hypermarket|mall|plaza|toko|mart|apotek|kopi|coffee|cafe|restoran|rumah\s*makan|warung|hotel|universitas|kampus|stasiun|bandara|laundry|bengkel|salon|spa|bakery|pizza|burger|chicken|seafood)\b',
  caseSensitive: false,
);
final _genericReceiptHeader = RegExp(
  r'^(struk|nota|bill|receipt|invoice|kwitansi|faktur)(?:\s+(pembayaran|belanja|transaksi))?$',
  caseSensitive: false,
);
final _subtotalLabel = RegExp(r'\b(sub\s*total|subtotal)\b', caseSensitive: false);
final _taxLabel = RegExp(r'\b(pb1|ppn|pajak|tax)\b', caseSensitive: false);
final _addressStart = RegExp(
  r'\b(blok|jl\.?|j[l1]\.?|jalan|no\.?|nomor|rt\.?|rw\.?|residence|gedung|lantai|lt\.?|suite)\b',
  caseSensitive: false,
);
final _addressLike = RegExp(
  r'\b(jl\.?|j[l1]\.?|jalan|blok|no\.?|nomor|kota|kabupaten|kecamatan|kelurahan|provinsi|residence|gedung|lantai|pos)\b',
  caseSensitive: false,
);
final _areaLike = RegExp(
  r'\b(kota|kabupaten|kecamatan|kelurahan|provinsi|kode\s*pos)\b',
  caseSensitive: false,
);

class _AmountCandidate {
  const _AmountCandidate(this.amount, this.priority, this.line);

  final double amount;
  final int priority;
  final int line;
}

class _FoundAmount {
  const _FoundAmount(this.amount, this.start);

  final double amount;
  final int start;
}

class _MerchantCandidate {
  const _MerchantCandidate(this.score, this.index, this.name);

  final int score;
  final int index;
  final String name;
}

/// Sebagian OCR mengembalikan seluruh struk dalam satu baris panjang.
/// Pisahkan kata kunci yang menandai awal baris logis sebelum diparsing.
String _expandMergedText(String text) {
  final lineCount = text.split(RegExp(r'[\r\n]+')).length;
  if (lineCount > 2 || text.length < 120) return text;

  var value = text.replaceAllMapped(
    RegExp(
      r'\b(sub\s*tot\w*|pb1|pbi|total|ter\s*ima|follow|kasir|waktu|tipe|nama|qris|dine\s*in|kembali|tunai)\b',
      caseSensitive: false,
    ),
    (match) => '\n${match.group(0)}',
  );
  value = value.replaceAllMapped(
    RegExp(r'\b\d{1,2}/\d{1,2}/\d{2,4}\b'),
    (match) => '\n${match.group(0)}',
  );
  value = value.replaceAllMapped(
    RegExp(r'\b\d{1,3}\s*[.,]\s*\d{3}\b'),
    (match) => '\n${match.group(0)}',
  );
  return value.replaceAll(RegExp(r'\n{2,}'), '\n').trim();
}

double? _parseTotalAmount(List<String> lines) {
  final candidates = <_AmountCandidate>[];

  for (var i = 0; i < lines.length; i++) {
    final cleaned = _stripDatesAndTimes(lines[i]);
    final lower = cleaned.toLowerCase();
    if (lines[i].isEmpty || lower.isEmpty) continue;

    final explicit = _explicitTotal.hasMatch(lower);
    final general = !explicit && _generalTotal.hasMatch(lower);
    final currency = !explicit && !general && _currencyWord.hasMatch(lower);
    if (!explicit && !general && !currency) continue;

    final amounts = _amountsFromLine(cleaned);
    if (amounts.isNotEmpty) {
      final chosen = explicit || general
          ? _amountNearKeyword(cleaned, amounts)
          : amounts.last.amount;
      candidates.add(
        _AmountCandidate(chosen, explicit ? 5 : general ? 4 : 2, i),
      );
      continue;
    }

    // Label "TOTAL" kadang terpisah dari angkanya di bawahnya.
    for (var j = i + 1; j < lines.length && j <= i + 3; j++) {
      final next = lines[j];
      final nextLower = next.toLowerCase();
      if (_isDateOrTimeLine(next) || _excludedAmountLine.hasMatch(nextLower)) {
        continue;
      }
      final nextAmounts = _amountsFromLine(_stripDatesAndTimes(next));
      if (nextAmounts.isNotEmpty) {
        candidates.add(
          _AmountCandidate(nextAmounts.last.amount, explicit ? 4 : 3, j),
        );
        break;
      }
      if (!_isSeparatorLine(next)) break;
    }
  }

  // Struk kafe sering tidak mencetak baris TOTAL, hanya SUBTOTAL + PB1/PPN.
  double? subtotal;
  double? tax;
  for (final line in lines) {
    final cleaned = _stripDatesAndTimes(line);
    final lower = cleaned.toLowerCase();
    final amounts = _amountsFromLine(cleaned);
    if (amounts.isEmpty) continue;
    if (subtotal == null && _subtotalLabel.hasMatch(lower)) {
      subtotal = amounts.last.amount;
    }
    if (tax == null && _taxLabel.hasMatch(lower)) {
      tax = amounts.last.amount;
    }
  }
  if (subtotal != null && tax != null) {
    final explicitExists =
        lines.any((line) => _explicitTotal.hasMatch(line.toLowerCase()));
    candidates.add(
      _AmountCandidate(subtotal + tax, explicitExists ? 4 : 5, lines.length),
    );
  }

  if (candidates.isEmpty) {
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();
      if (_isDateOrTimeLine(line) || _excludedAmountLine.hasMatch(lower)) {
        continue;
      }
      for (final amount in _amountsFromLine(_stripDatesAndTimes(line))) {
        candidates.add(_AmountCandidate(amount.amount, 1, i));
      }
    }
  }

  if (candidates.isEmpty) return null;

  candidates.sort((a, b) {
    final priority = b.priority.compareTo(a.priority);
    if (priority != 0) return priority;
    final value = b.amount.compareTo(a.amount);
    if (value != 0) return value;
    return a.line.compareTo(b.line);
  });
  return candidates.first.amount;
}

double _amountNearKeyword(String line, List<_FoundAmount> amounts) {
  final lower = line.toLowerCase();
  final keywords = _keywordPosition.allMatches(lower).toList();
  if (keywords.isEmpty) return amounts.last.amount;

  final keyword = keywords.last;
  final usable = amounts.where((candidate) {
    if (candidate.start < keyword.end) return true;
    final between = lower.substring(
      keyword.end,
      candidate.start > lower.length ? lower.length : candidate.start,
    );
    return !_amountBlocker.hasMatch(between);
  }).toList();

  final pool = usable.isEmpty ? amounts : usable;
  pool.sort((a, b) {
    final distanceA = (a.start - keyword.start).abs();
    final distanceB = (b.start - keyword.start).abs();
    if (distanceA != distanceB) return distanceA.compareTo(distanceB);
    return b.amount.compareTo(a.amount);
  });
  return pool.first.amount;
}

List<_FoundAmount> _amountsFromLine(String line) {
  final result = <_FoundAmount>[];
  // Label seperti PB1 atau IJN1 bukan angka; buang digit yang menempel
  // pada huruf supaya tidak ikut terbaca sebagai nominal.
  final normalized = line.replaceAllMapped(
    RegExp(r'\b([A-Za-z]+)\d+\b'),
    (match) => '${match.group(1)} ',
  );
  // Termasuk O/o/l/I karena OCR sering salah membaca angka.
  final pattern = RegExp(
    r'(?:\b(?:rp|idr)\b\s*)?([0-9][0-9.,\sOolI]*)',
    caseSensitive: false,
  );
  for (final match in pattern.allMatches(normalized)) {
    // Nomor nota seperti 261201-0064 bukan nominal.
    if (match.end < normalized.length &&
        normalized[match.end] == '-' &&
        match.end + 1 < normalized.length &&
        RegExp(r'\d').hasMatch(normalized[match.end + 1])) {
      continue;
    }
    final amount = _parseAmountToken(match.group(1) ?? '');
    if (amount != null) result.add(_FoundAmount(amount, match.start));
  }
  return result;
}

double? _parseAmountToken(String raw) {
  var token = raw.replaceAll(RegExp(r'\s+'), '');
  token = token
      .replaceAll('O', '0')
      .replaceAll('o', '0')
      .replaceAll('l', '1')
      .replaceAll('I', '1');
  token = token.replaceAll(RegExp(r'^[^0-9.,]+|[^0-9.,]+$'), '');
  if (!RegExp(r'\d').hasMatch(token)) return null;

  final separators = RegExp(r'[.,]').allMatches(token).toList();
  if (separators.isNotEmpty) {
    final last = separators.last;
    final digitsAfter = token.length - last.end;
    if (digitsAfter == 3) {
      // Format Indonesia: 45.000 / 1.234.567.
      token = token.replaceAll(RegExp(r'[.,]'), '');
    } else if (digitsAfter == 1 || digitsAfter == 2) {
      // Format desimal: 12.500,00.
      final integerPart = token
          .substring(0, last.start)
          .replaceAll(RegExp(r'[.,]'), '');
      token = '$integerPart.${token.substring(last.end)}';
    } else {
      token = token.replaceAll(RegExp(r'[.,]'), '');
    }
  }

  if (RegExp(r'[^\d.]').hasMatch(token)) return null;
  if (RegExp(r'\.').allMatches(token).length > 1) return null;
  if (token.replaceAll(RegExp(r'\D'), '').length > 9) return null;

  final amount = double.tryParse(token);
  if (amount == null || amount < 500 || amount > 50000000) return null;
  return amount;
}

String _stripDatesAndTimes(String line) => line
    .replaceAll(RegExp(r'\b\d{1,4}[-./]\d{1,2}[-./]\d{2,4}\b'), ' ')
    .replaceAll(RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?\b'), ' ');

bool _isDateOrTimeLine(String line) => RegExp(
      r'\b\d{1,4}[-./]\d{1,2}[-./]\d{2,4}\b|\b\d{1,2}:\d{2}\b',
    ).hasMatch(line);

bool _isSeparatorLine(String line) =>
    line.isEmpty || RegExp(r'^[-=_:\s]+$').hasMatch(line);

DateTime? _parseDate(String text) {
  final lines = text.split(RegExp(r'[\r\n]+'));

  for (final line in lines) {
    final lower = line.toLowerCase();
    if (RegExp(r'\b(waktu|tanggal|tgl|date|time)\b').hasMatch(lower)) {
      final parsed = _extractDateFromLine(line);
      if (parsed != null) return parsed;
    }
  }

  for (final line in lines) {
    final lower = line.toLowerCase();
    if (RegExp(r'\b(meja|table|inv|invoice|telp|phone|hp)\b').hasMatch(lower)) {
      continue;
    }
    final parsed = _extractDateFromLine(line);
    if (parsed != null) return parsed;
  }

  return _extractDateFromLine(text);
}

DateTime? _extractDateFromLine(String text) {
  final namedDate = RegExp(
    r'\b(\d{1,2})\s+(jan|feb|mar|apr|mei|may|jun|jul|agu|aug|sep|okt|oct|nop|nov|des|dec)[a-z]*\s+(\d{2,4})\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (namedDate != null) {
    final day = int.parse(namedDate.group(1)!);
    final monthStr = namedDate.group(2)!.toLowerCase();
    var year = int.parse(namedDate.group(3)!);
    if (year < 100) year += 2000;

    const monthMap = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'mei': 5, 'may': 5,
      'jun': 6, 'jul': 7, 'agu': 8, 'aug': 8, 'sep': 9, 'okt': 10,
      'oct': 10, 'nop': 11, 'nov': 11, 'des': 12, 'dec': 12,
    };
    return _validDate(year, monthMap[monthStr] ?? 1, day);
  }

  final isoDate = RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b').firstMatch(text);
  if (isoDate != null) {
    return _validDate(
      int.parse(isoDate.group(1)!),
      int.parse(isoDate.group(2)!),
      int.parse(isoDate.group(3)!),
    );
  }

  final localDate =
      RegExp(r'\b(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})\b').firstMatch(text);
  if (localDate != null) {
    final day = int.parse(localDate.group(1)!);
    final month = int.parse(localDate.group(2)!);
    var year = int.parse(localDate.group(3)!);
    if (year < 100) year += 2000;
    final parsed = _validDate(year, month, day);
    if (parsed != null) return parsed;
  }

  return null;
}

DateTime? _validDate(int year, int month, int day) {
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

String? _parseMerchant(List<String> lines) {
  final excluded = RegExp(
    r'\b(subtotal|total|pajak|tax|ppn|pb1|service\s*charge|kasir|cashier|wifi|password|meja|table|waktu|jam|tanggal|date|time|telp|phone|hp|wa|no\.?|kembali|change|tunai|cash|qris|oris|debit|kartu|card|ter\s*ima\s*kasih|thank\s*you|selamat|datang|sistem|system|order|take\s*away|dine\s*in|tipe|nama|antrean|antrian|qty|item|harga|pelanggan|customer|invoice|rounding|guest|powered|olsera|pos)\b',
    caseSensitive: false,
  );
  final candidates = <_MerchantCandidate>[];

  for (var i = 0; i < lines.length && i < 12; i++) {
    final line = lines[i].trim();
    if (line.length < 3 || line.length > 140) continue;
    if (_genericReceiptHeader.hasMatch(line)) continue;
    if (_areaLike.hasMatch(line)) continue;
    if (_isDateOrTimeLine(line)) continue;

    // Nama toko sering digabung dengan alamat, misalnya
    // "Robucca I jen Nirwana Blok D No. IA, Jl. ...".
    var name = _cleanLabel(line);
    final address = _addressStart.firstMatch(name);
    if (address != null && address.start > 0) {
      name = name.substring(0, address.start);
    }
    final comma = name.indexOf(',');
    if (comma > 0) name = name.substring(0, comma);
    name = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    name = name.replaceAll(RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9]+$'), '');

    if (name.length < 3 || name.length > 40) continue;
    if (excluded.hasMatch(name.toLowerCase())) continue;
    // "8lok D", "Blok D No. 1A", dsb. adalah alamat, bukan nama toko.
    if (RegExp(r'^\d').hasMatch(name)) continue;
    if (_addressLike.hasMatch(name)) continue;
    if (_amountsFromLine(_stripDatesAndTimes(name)).isNotEmpty) continue;
    if (!RegExp(r'[A-Za-z]{3,}').hasMatch(name)) continue;
    final words = name.split(RegExp(r'\s+')).length;
    if (words > 5) continue;

    var score = 0;
    if (_brandKeywords.hasMatch(name)) score += 6;
    if (i < 4) score += 3;
    // Nama toko umumnya lebih dari satu kata, sedangkan judul kolom
    // struk (NO, Nama, Tipe, Kasir, ...) hampir selalu satu kata.
    if (words >= 2) score += 2;
    if (name == name.toUpperCase()) score += 1;
    if (words <= 4) score += 1;
    candidates.add(_MerchantCandidate(score, i, name));
  }

  if (candidates.isEmpty) return _parseFallbackLocation(lines);
  candidates.sort((a, b) {
    final score = b.score.compareTo(a.score);
    if (score != 0) return score;
    return a.index.compareTo(b.index);
  });
  return candidates.first.name;
}

/// Kalau nama toko tidak tercetak/terbaca (misalnya struk POS hanya
/// menampilkan alamat), pakai baris alamat sebagai lokasi pengeluaran.
String? _parseFallbackLocation(List<String> lines) {
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (!_addressLike.hasMatch(line) && !_addressStart.hasMatch(line)) {
      continue;
    }
    if (_isDateOrTimeLine(line)) continue;

    final parts = <String>[line];
    if (i + 1 < lines.length &&
        _areaLike.hasMatch(lines[i + 1]) &&
        !_isDateOrTimeLine(lines[i + 1])) {
      parts.add(lines[i + 1].trim());
    }
    var value = parts
        .join(', ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst(RegExp(r'^[Jj][1lI]\s*\.?\s*'), 'Jl. ')
        .trim();
    value = value.replaceAll(RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9]+$'), '');
    if (value.length < 4) continue;
    if (value.length > 70) value = value.substring(0, 70).trim();
    return value;
  }
  return null;
}

String _cleanLabel(String line) {
  var cleaned = line.replaceAll(RegExp(r'\s+'), ' ').trim();
  cleaned = cleaned.replaceAll(
    RegExp(
      r'^(struk|nota|bill|receipt|invoice|kwitansi|faktur)\s+(pembayaran|belanja|transaksi)?\s*',
      caseSensitive: false,
    ),
    '',
  );
  cleaned = cleaned.replaceAll(RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9]+$'), '');
  return cleaned.trim();
}

String? _parsePurpose(List<String> lines, String? merchant) {
  final excluded = RegExp(
    r'\b(sub\s*tot\w*|total|pajak|tax|ppn|pb1|service\s*charge|tunai|cash|kembali|change|transfer|qris|oris|debit|kartu|card|kasir|cashier|wifi|password|ter\s*ima\s*kasih|thank\s*you|selamat|datang|sistem|system|struk|nota|bill|receipt|invoice|waktu|tanggal|date|time|meja|table|no\.?|telp|phone|hp|dine\s*in|take\s*away|antrian|antrean|nama|tipe|follow|harga|qty|item|pelanggan|customer|order)\b',
    caseSensitive: false,
  );
  final merchantLower = merchant?.toLowerCase();
  final items = <String>[];

  // Baris item biasanya diawali jumlah, mis. "1x Double Cream Matcha".
  // Prioritaskan pola ini supaya nama toko/alamat tidak ikut terpilih.
  final quantityItem = RegExp(r'^\s*\d+\s*(?:x|pcs|pc)\b', caseSensitive: false);
  for (final line in lines) {
    if (!quantityItem.hasMatch(line)) continue;
    final lower = line.toLowerCase();
    if (merchantLower != null && lower.contains(merchantLower)) continue;
    if (_isDateOrTimeLine(line)) continue;
    final item = _extractItemName(line);
    if (item != null && !items.contains(item)) {
      items.add(item);
      if (items.length >= 2) break;
    }
  }
  if (items.isNotEmpty) return items.join(', ');

  for (final line in lines) {
    final lower = line.toLowerCase();
    if (merchantLower != null && lower.contains(merchantLower)) continue;
    if (excluded.hasMatch(lower)) continue;
    if (_addressLike.hasMatch(line)) continue;
    if (_isDateOrTimeLine(line)) continue;

    final item = _extractItemName(line);
    if (item != null && !items.contains(item)) {
      items.add(item);
      if (items.length >= 2) break;
    }
  }

  if (items.isNotEmpty) return items.join(', ');
  if (merchant != null && merchant.isNotEmpty) return 'Belanja di $merchant';
  return null;
}

String? _extractItemName(String line) {
  var value = line.trim();
  value = value.replaceAll(RegExp(r'^[•*\-]\s*'), '');
  value = value.replaceAll(
    RegExp(r'^\d+\s*(?:x|pcs|pc)?\s*', caseSensitive: false),
    '',
  );
  value = value.replaceAll(
    RegExp(
      r'(?:\s*(?:rp\.?\s*|idr\s*)?[0-9][0-9.,\sOolI]*\s*(?:,-)?)+$',
      caseSensitive: false,
    ),
    '',
  );
  value = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  value = value.replaceAll(RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9]+$'), '');
  value = value.replaceAll(RegExp(r'\s+\d+[.)]?$'), '');

  if (value.length < 4 || value.length > 40) return null;
  if (!RegExp(r'[A-Za-z]{4}').hasMatch(value)) return null;
  if (RegExp(
    r'\b(total|sub\s*tot\w*|pajak|tax|kembali|change|tunai|cash|qris|kasir|wifi|ter\s*ima\s*kasih|follow|struk|nota|bill|receipt|invoice|tanggal|date|waktu|time|meja|table)\b',
    caseSensitive: false,
  ).hasMatch(value)) {
    return null;
  }
  return value;
}
