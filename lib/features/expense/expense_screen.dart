import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uku_app/data/category_lucide_icons.dart';
import 'package:uku_app/data/uku_store.dart';
import 'package:uku_app/data/notification_service.dart';
import 'package:uku_app/features/expense/receipt_ocr.dart';
import 'package:uku_app/features/expense/receipt_text_parser.dart';
import 'package:uku_app/widgets/app_back_button.dart';

class ExpenseScreen extends StatefulWidget {
  const ExpenseScreen({
    super.key,
    required this.store,
    this.initialCategory,
  });
  final UkuStore store;
  final String? initialCategory;

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ReceiptScanPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final frame = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: size.width * 0.76,
      height: size.height * 0.66,
    );
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;
    final corner = size.width * 0.09;

    canvas
      ..drawLine(frame.topLeft, frame.topLeft + Offset(corner, 0), paint)
      ..drawLine(frame.topLeft, frame.topLeft + Offset(0, corner), paint)
      ..drawLine(frame.topRight, frame.topRight + Offset(-corner, 0), paint)
      ..drawLine(frame.topRight, frame.topRight + Offset(0, corner), paint)
      ..drawLine(frame.bottomLeft, frame.bottomLeft + Offset(corner, 0), paint)
      ..drawLine(frame.bottomLeft, frame.bottomLeft + Offset(0, -corner), paint)
      ..drawLine(
          frame.bottomRight, frame.bottomRight + Offset(-corner, 0), paint)
      ..drawLine(
          frame.bottomRight, frame.bottomRight + Offset(0, -corner), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _location = TextEditingController();
  final _purpose = TextEditingController();
  int _step = 0;
  String? category;
  String? method = 'Tunai';
  String inputMode = 'Manual';
  DateTime selectedDate = DateTime.now();
  final _imagePicker = ImagePicker();
  Uint8List? _billImage;
  bool _showBillCamera = false;
  CameraController? _cameraController;
  bool _cameraLoading = false;
  bool _isRecognizingBill = false;
  String? _cameraError;
  String? _billScanMessage;

  @override
  void initState() {
    super.initState();
    if (widget.initialCategory != null) {
      category = widget.initialCategory;
      _step = 1;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await widget.store.refreshExpenseCategories();
      if (mounted) setState(() {});
    });
  }

  static const inputModes = ['Manual', 'Foto Bill'];

  /// Kategori diambil dari web admin; daftar bawaan hanya cadangan.
  List<CategoryOption> get _categories => widget.store.expenseCategories;

  CategoryOption? _optionFor(String? name) {
    if (name == null) return null;
    for (final option in _categories) {
      if (option.name == name) return option;
    }
    return null;
  }

  final methods = const ['Tunai', 'Bank', 'Qris'];

  @override
  void dispose() {
    _cameraController?.dispose();
    _amount.dispose();
    _location.dispose();
    _purpose.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: Color(0xFFFA9D2B))),
        child: child!,
      ),
    );
    if (picked != null) setState(() => selectedDate = picked);
  }

  Future<void> _save() async {
    final selectedCategory = category;
    final selectedMethod = method;
    if (selectedCategory == null || !_formKey.currentState!.validate()) return;
    if (selectedMethod == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih metode pembayaran')),
      );
      return;
    }
    final amount =
        double.tryParse(_amount.text.replaceAll('.', '').replaceAll(',', '')) ??
            0;
    final expense = Expense(
      category: selectedCategory,
      amount: amount,
      date: selectedDate,
      location: _location.text.trim(),
      purpose: _purpose.text.trim(),
      method: selectedMethod,
    );
    var saveMessage = 'Pengeluaran berhasil dicatat';
    try {
      await widget.store.recordExpense(expense);
      NotificationService.instance.showExpenseNotification(
        expense.purpose.isNotEmpty ? expense.purpose : expense.category,
        expense.amount,
      );
      if (widget.store.budget > 0 && widget.store.remainingBudget < widget.store.budget * 0.2) {
        NotificationService.instance.showBudgetWarningNotification(widget.store.remainingBudget);
      }
    } on Exception {
      if (widget.store.isApiBacked) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Pengeluaran gagal disimpan ke server.')),
        );
        return;
      }
      saveMessage =
          'Pengeluaran dicatat, tetapi gagal disimpan untuk sesi berikutnya.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saveMessage)),
    );
    _amount.clear();
    _location.clear();
    _purpose.clear();
    setState(() {
      selectedDate = DateTime.now();
      category = null;
      method = null;
      _step = 0;
      _billImage = null;
      _showBillCamera = false;
      _isRecognizingBill = false;
      _billScanMessage = null;
    });
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  void _selectCategory(String value) {
    setState(() {
      category = value;
      _showBillCamera = inputMode == 'Foto Bill';
    });
    if (inputMode == 'Foto Bill') {
      _initializeCamera();
      return;
    }
    Future<void>.delayed(const Duration(milliseconds: 280), () {
      if (!mounted || category != value || _step != 0) return;
      setState(() => _step = 1);
    });
  }

  Widget _buildAddCategoryTile() {
    return Semantics(
      button: true,
      label: 'Tambah kategori',
      child: InkWell(
        onTap: _openAddCategoryDialog,
        borderRadius: BorderRadius.circular(10),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFFD1D5DB),
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.add,
                size: 26,
                color: Color(0xFF9CA3AF),
              ),
            ),
            const SizedBox(height: 3),
            const Text(
              'Tambah',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddCategoryDialog() async {
    final nameController = TextEditingController();
    var selectedIcon = 'utensils';
    String? errorText;

    final added = await showDialog<CategoryOption>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> submit() async {
            final name = nameController.text.trim();
            if (name.isEmpty) {
              setDialogState(() => errorText = 'Nama kategori wajib diisi.');
              return;
            }
            final duplicate = widget.store.expenseCategories.any(
              (option) => option.name.toLowerCase() == name.toLowerCase(),
            );
            if (duplicate) {
              setDialogState(() => errorText = 'Kategori "$name" sudah ada.');
              return;
            }
            try {
              final option = await widget.store.addExpenseCategory(
                name: name,
                iconKey: selectedIcon,
              );
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop(option);
              }
            } on Exception catch (error) {
              setDialogState(() => errorText = error.toString());
            }
          }

          return AlertDialog(
            title: const Text('Tambah kategori'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Nama kategori',
                      hintText: 'Contoh: Gim',
                      errorText: errorText,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Ikon',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 156,
                    child: GridView.builder(
                      shrinkWrap: true,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                      ),
                      itemCount: categoryIconKeys.length,
                      itemBuilder: (context, index) {
                        final key = categoryIconKeys[index];
                        final selected = key == selectedIcon;
                        return InkWell(
                          onTap: () =>
                              setDialogState(() => selectedIcon = key),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFF9C846)
                                  : const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(8),
                              border: selected
                                  ? Border.all(
                                      color: const Color(0xFFFAAE36),
                                      width: 2,
                                    )
                                  : null,
                            ),
                            child: Icon(
                              lucideIconForKey(key),
                              size: 18,
                              color: selected
                                  ? const Color(0xFF1F2937)
                                  : const Color(0xFF6B7280),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                onPressed: submit,
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      ),
    );

    nameController.dispose();
    if (added == null || !mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Kategori "${added.name}" ditambahkan')),
    );
  }

  Future<void> _pickBillImage(ImageSource source) async {
    try {
      final image = await _imagePicker.pickImage(source: source);
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _billImage = bytes;
        _billScanMessage = null;
      });
      await _recognizeBill(image.path);
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka gambar')),
      );
    }
  }

  Future<void> _recognizeBill(String imagePath) async {
    if (!ReceiptOcr.isSupported) {
      setState(() {
        _billScanMessage =
            'Pembacaan otomatis tersedia di aplikasi Android dan iOS.';
      });
      _continueFromBillCamera();
      return;
    }

    setState(() {
      _isRecognizingBill = true;
      _billScanMessage = null;
    });
    try {
      final recognizedText = await ReceiptOcr.recognize(imagePath);
      if (!mounted) return;
      // Sengaja tidak dibungkus kDebugMode: log ini dibutuhkan saat
      // mengkalibrasi pembaca struk pada build release di HP fisik.
      final imageFile = File(imagePath);
      final imageSize =
          imageFile.existsSync() ? imageFile.lengthSync() : -1;
      debugPrint(
        '[ReceiptOCR] gambar=$imagePath ukuran=$imageSize '
        'panjangTeks=${recognizedText.length}',
      );
      debugPrint('[ReceiptOCR] Teks terbaca: $recognizedText');
      final result = parseReceiptText(recognizedText);
      await ReceiptOcr.dumpDebug(
        'WAKTU: ${DateTime.now()}\n'
        '--- TEKS OCR MENTAH ---\n'
        '$recognizedText\n'
        '--- HASIL PARSER ---\n'
        'jumlah=${result.amount}\n'
        'tanggal=${result.date}\n'
        'lokasi=${result.merchant}\n'
        'tujuan=${result.purpose}\n',
        imageBytes: _billImage,
      );
      if (!mounted) return;
      debugPrint(
        '[ReceiptOCR] nominal=${result.amount}, tanggal=${result.date}, '
        'lokasi=${result.merchant}, tujuan=${result.purpose}',
      );

      final detected = <String>[];
      if (result.amount != null) {
        detected.add('nominal Rp ${result.amount!.toStringAsFixed(0)}');
      }
      if (result.date != null) {
        final day = result.date!.day.toString().padLeft(2, "0");
        final month = result.date!.month.toString().padLeft(2, "0");
        detected.add('tanggal $day/$month/${result.date!.year}');
      }
      if (result.merchant != null && result.merchant!.isNotEmpty) {
        detected.add('lokasi ${result.merchant}');
      }
      if (result.purpose != null && result.purpose!.isNotEmpty) {
        detected.add('tujuan ${result.purpose}');
      }
      if (detected.isEmpty) {
        detected.add(
          recognizedText.isEmpty
              ? 'teks bill belum terbaca'
              : 'field bill belum terbaca',
        );
      }
      if (result.amount == null) detected.add('nominal isi manual');

      setState(() {
        // Selalu timpa dengan hasil bill terbaru supaya nilai bill
        // sebelumnya tidak tertinggal di field.
        _amount.text =
            result.amount != null ? result.amount!.toStringAsFixed(0) : '';
        if (result.date != null) selectedDate = result.date!;
        _location.text = result.merchant ?? '';
        _purpose.text = result.purpose ?? '';
        _isRecognizingBill = false;
        _billScanMessage = recognizedText.trim().isEmpty
            ? 'Teks pada bill tidak terbaca. Coba foto lebih dekat, pastikan terang dan tidak blur, atau pilih dari galeri.'
            : 'Terdeteksi: ${detected.join(" · ")}. Periksa kembali sebelum menyimpan.';
      });
      _continueFromBillCamera();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isRecognizingBill = false;
        _billScanMessage = 'Pembacaan gagal. Anda tetap bisa mengisi manual.';
      });
      _continueFromBillCamera();
    }
  }

  Future<void> _initializeCamera() async {
    setState(() {
      _cameraLoading = true;
      _cameraError = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('NoCamera', 'Kamera tidak ditemukan');
      }
      final controller = CameraController(
        cameras.first,
        // Resolusi medium terlalu rendah untuk teks struk kecil.
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controller.initialize();
      // Pastikan kamera fokus dan eksposur otomatis supaya teks tajam.
      try {
        await controller.setFocusMode(FocusMode.auto);
      } catch (_) {}
      try {
        await controller.setExposureMode(ExposureMode.auto);
      } catch (_) {}
      if (!mounted || !_showBillCamera) {
        await controller.dispose();
        return;
      }
      setState(() {
        _cameraController = controller;
        _cameraLoading = false;
      });
    } on CameraException catch (error) {
      if (!mounted) return;
      setState(() {
        _cameraLoading = false;
        _cameraError = error.description ?? error.code;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraLoading = false;
        _cameraError = 'Tidak dapat mengakses kamera';
      });
    }
  }

  Future<void> _captureImage() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      // Arahkan fokus & eksposur ke tengah (area bingkai struk) dan beri
      // waktu kamera mengunci fokus sebelum gambar diambil.
      try {
        await controller.setFocusPoint(const Offset(0.5, 0.5));
      } catch (_) {}
      try {
        await controller.setExposurePoint(const Offset(0.5, 0.5));
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 450));
      final image = await controller.takePicture();
      final bytes = await image.readAsBytes();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _billImage = bytes;
        _cameraController = null;
        _billScanMessage = null;
      });
      await controller.dispose();
      await _recognizeBill(image.path);
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat mengambil foto')),
      );
    }
  }

  void _closeBillCamera() {
    final controller = _cameraController;
    setState(() {
      _showBillCamera = false;
      _billImage = null;
      _cameraController = null;
      _cameraLoading = false;
      _isRecognizingBill = false;
      _billScanMessage = null;
    });
    controller?.dispose();
  }

  void _retakeBillImage() {
    setState(() {
      _billImage = null;
      _billScanMessage = null;
      _showBillCamera = true;
    });
    _initializeCamera();
  }

  void _continueFromBillCamera() {
    final controller = _cameraController;
    setState(() {
      _showBillCamera = false;
      _step = 1;
      _cameraController = null;
    });
    controller?.dispose();
  }

  Widget _cameraActionButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xFFFF8800),
          foregroundColor: Colors.white,
        ),
        icon: Icon(icon, size: 23),
      ),
    );
  }

  Widget _buildBillCamera() {
    return SafeArea(
      child: Container(
        color: const Color(0xFF424242),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Catat Pengeluaran foto bill',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 8),
            if (_isRecognizingBill) ...[
              const LinearProgressIndicator(color: Color(0xFFFF8800)),
              const SizedBox(height: 6),
              const Text(
                'Membaca nominal, tanggal, lokasi, dan tujuan bill...',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ] else if (_billScanMessage != null) ...[
              Text(
                _billScanMessage!,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 6),
            ],
            Expanded(
              child: ColoredBox(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_billImage != null)
                      Image.memory(_billImage!, fit: BoxFit.contain),
                    if (_billImage == null &&
                        _cameraController?.value.isInitialized == true)
                      CameraPreview(_cameraController!),
                    if (_billImage == null &&
                        _cameraController?.value.isInitialized == true)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(painter: _ReceiptScanPainter()),
                        ),
                      ),
                    if (_billImage == null &&
                        _cameraController?.value.isInitialized != true)
                      Center(
                        child: _cameraLoading
                            ? const CircularProgressIndicator(
                                color: Color(0xFFFF8800),
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _cameraError ?? 'Kamera belum dimulai',
                                    style: const TextStyle(color: Colors.white),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: _initializeCamera,
                                    icon: const Icon(Icons.refresh),
                                    label: const Text('Coba lagi'),
                                  ),
                                ],
                              ),
                      ),
                    Positioned(
                      top: 12,
                      left: 0,
                      child: AppBackButton(
                        tooltip: 'Kembali ke kategori',
                        onPressed: _closeBillCamera,
                      ),
                    ),
                    Positioned(
                      bottom: 24,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _cameraActionButton(
                            tooltip: 'Pilih foto dari galeri',
                            icon: Icons.image_outlined,
                            onPressed: _isRecognizingBill
                                ? null
                                : () => _pickBillImage(ImageSource.gallery),
                          ),
                          const SizedBox(width: 20),
                          _cameraActionButton(
                            tooltip: 'Ambil foto',
                            icon: Icons.camera_alt_outlined,
                            onPressed: _isRecognizingBill
                                ? null
                                : _cameraController?.value.isInitialized == true
                                    ? _captureImage
                                    : () => _pickBillImage(ImageSource.camera),
                          ),
                          const SizedBox(width: 20),
                          _cameraActionButton(
                            tooltip: 'Lanjutkan',
                            icon: Icons.check,
                            onPressed: _isRecognizingBill
                                ? null
                                : _continueFromBillCamera,
                          ),
                        ],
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

  void _selectMethod(String value) {
    setState(() => method = value);
  }

  void _selectInputMode(String value) {
    setState(() {
      inputMode = value;
      method = value == 'Foto Bill' ? null : 'Tunai';
    });
  }

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Colors.black12)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Colors.black12)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFFA9D2B))),
      );

  Widget _buildInputModeSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          for (final mode in inputModes)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _selectInputMode(mode),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: inputMode == mode
                        ? const Color(0xFFFF8800)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    mode,
                    style: TextStyle(
                      color: inputMode == mode
                          ? Colors.white
                          : const Color(0xFFFF8800),
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showBillCamera) return _buildBillCamera();

    return SafeArea(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            SizedBox(
              height: 100,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 12,
                    child: AppBackButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 58),
                      child: const Text(
                        'Catat Pengeluaran',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _buildInputModeSelector(),
            const SizedBox(height: 18),
            if (inputMode == 'Foto Bill' && _billImage != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFFD180)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _billImage!,
                        height: 130,
                        fit: BoxFit.contain,
                      ),
                    ),
                    if (_isRecognizingBill) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(
                        color: Color(0xFFFF8800),
                      ),
                    ] else if (_billScanMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _billScanMessage!,
                        style: const TextStyle(
                          color: Color(0xFF8A4B08),
                          fontSize: 12,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _retakeBillImage,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Foto ulang'),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFE07A00),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_step == 0) ...[
              const Align(
                alignment: Alignment.center,
                child: Text(
                  'Pilih jenis pengeluaran',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 7),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _categories.length + 1,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisExtent: 88,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 4,
                ),
                itemBuilder: (context, index) {
                  if (index == _categories.length) {
                    return _buildAddCategoryTile();
                  }
                  final item = _categories[index];
                  final name = item.name;
                  final selected = category == name;
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: name,
                    child: InkWell(
                      onTap: () => _selectCategory(name),
                      borderRadius: BorderRadius.circular(10),
                      child: Column(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFF9C846)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFFFAAE36)
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              lucideIconForKey(item.iconKey),
                              size: 26,
                              color: selected
                                  ? const Color(0xFF1F2937)
                                  : const Color(0xFF6B7280),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, height: 1.1),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ] else ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFFFAAE36).withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    if (category != null)
                      Icon(
                        lucideIconForKey(_optionFor(category)?.iconKey),
                        size: 20,
                        color: const Color(0xFFB45309),
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Kategori Terpilih',
                            style:
                                TextStyle(fontSize: 10, color: Colors.black54),
                          ),
                          Text(
                            category ?? 'Belum dipilih',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE07A00),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _step = 0),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: const Color(0xFFFAAE36),
                      ),
                      child: const Text('Ganti',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
              const Text('Jumlah',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 7),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: _decoration('Rp 0'),
                validator: (value) {
                  final n = double.tryParse((value ?? '')
                          .replaceAll('.', '')
                          .replaceAll(',', '')) ??
                      0;
                  if (n <= 0) return 'Masukkan jumlah pengeluaran';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [10000, 20000, 50000, 100000].map((preset) {
                  return ActionChip(
                    label: Text(
                      '+${preset >= 1000 ? "${preset ~/ 1000}rb" : preset.toString()}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFE07A00),
                      ),
                    ),
                    backgroundColor: const Color(0xFFFFF3E0),
                    side: const BorderSide(color: Color(0xFFFFD180)),
                    onPressed: () {
                      final current = double.tryParse(_amount.text
                              .replaceAll('.', '')
                              .replaceAll(',', '')) ??
                          0;
                      final total = (current + preset).round();
                      _amount.text = total.toString();
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              const Text('Mau catat untuk kapan?',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 7),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(8),
                child: InputDecorator(
                  decoration: _decoration('Pilih tanggal'),
                  child: Text(
                      '${selectedDate.day.toString().padLeft(2, '0')}/${selectedDate.month.toString().padLeft(2, '0')}/${selectedDate.year}'),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Lokasi pengeluaran',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 7),
              TextFormField(
                  controller: _location,
                  decoration: _decoration('Contoh: Mall / Kampus')),
              const SizedBox(height: 14),
              const Text('Pengeluaran untuk apa?',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 7),
              TextFormField(
                  controller: _purpose,
                  decoration: _decoration('Untuk apa pengeluaran ini?')),
              const SizedBox(height: 14),
              const Text('Metode',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 7),
              Row(
                  children: methods
                      .map((item) => Expanded(
                              child: Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: ChoiceChip(
                              label: SizedBox(
                                  width: double.infinity,
                                  child: Center(
                                      child: Text(item,
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: method == item
                                                  ? Colors.white
                                                  : Colors.black)))),
                              selected: method == item,
                              selectedColor: const Color(0xFFFA9D2B),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Colors.black12),
                              onSelected: (_) => _selectMethod(item),
                            ),
                          )))
                      .toList()),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFA9D2B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Simpan',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
