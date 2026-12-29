import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../providers/app_providers.dart';

/// Provider & Professional Onboarding screen for Furniture, Carpets, Paints,
/// Lighting, Décor, Materials, and Service Professionals.
class ProviderOnboardingScreen extends ConsumerStatefulWidget {
  const ProviderOnboardingScreen({super.key});

  @override
  ConsumerState<ProviderOnboardingScreen> createState() =>
      _ProviderOnboardingScreenState();
}

class _ProviderOnboardingScreenState
    extends ConsumerState<ProviderOnboardingScreen> {
  static const List<String> _providerTypes = [
    'Furniture',
    'Carpets',
    'Paints',
    'Lighting',
    'Décor',
    'Materials',
  ];
  static const List<String> _proCategories = [
    'Interior Designers',
    'Painters',
    'Carpenters',
    'Electricians',
    'Plumbers',
    'Contractors',
  ];

  List<Map<String, dynamic>> _mySellers = const [];
  List<Map<String, dynamic>> _myPros = const [];
  bool _loading = false;
  bool _submitting = false;

  // Seller form
  final _bizNameCtrl = TextEditingController();
  final _bizEmailCtrl = TextEditingController();
  final _bizPhoneCtrl = TextEditingController();
  final _bizCityCtrl = TextEditingController();
  final _bizGstCtrl = TextEditingController();
  final _bizAreasCtrl = TextEditingController();
  String _sellerType = 'Furniture';

  // Product form
  String? _selectedSellerId;
  String _productCategory = 'Furniture';
  final _prodNameCtrl = TextEditingController();
  final _prodBrandCtrl = TextEditingController();
  final _prodPriceCtrl = TextEditingController();
  final _prodUnitCtrl = TextEditingController(text: 'piece');
  final _prodWidthCtrl = TextEditingController();
  final _prodDepthCtrl = TextEditingController();
  final _prodHeightCtrl = TextEditingController();
  final _prodCoverageCtrl = TextEditingController();
  final _prodFinishCtrl = TextEditingController();
  final _prodHexCtrl = TextEditingController();
  final _prodStockCtrl = TextEditingController();
  final _prodWarrantyCtrl = TextEditingController();
  final _prodMoqCtrl = TextEditingController(text: '1');
  final _prodDescCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  Uint8List? _prodImageBytes;
  String? _prodImageName;
  String? _prodImageStorageKey;
  bool _uploadingImg = false;

  // Professional form
  final _proNameCtrl = TextEditingController();
  final _proSpecCtrl = TextEditingController();
  final _proPhoneCtrl = TextEditingController();
  final _proCityCtrl = TextEditingController();
  final _proExpCtrl = TextEditingController(text: '5');
  final _proChargeCtrl = TextEditingController(text: '1500');
  String _proCategory = 'Interior Designers';

  @override
  void initState() {
    super.initState();
    _loadMine();
  }

  @override
  void dispose() {
    _bizNameCtrl.dispose();
    _bizEmailCtrl.dispose();
    _bizPhoneCtrl.dispose();
    _bizCityCtrl.dispose();
    _bizGstCtrl.dispose();
    _bizAreasCtrl.dispose();
    _prodNameCtrl.dispose();
    _prodBrandCtrl.dispose();
    _prodPriceCtrl.dispose();
    _prodUnitCtrl.dispose();
    _prodWidthCtrl.dispose();
    _prodDepthCtrl.dispose();
    _prodHeightCtrl.dispose();
    _prodCoverageCtrl.dispose();
    _prodFinishCtrl.dispose();
    _prodHexCtrl.dispose();
    _prodStockCtrl.dispose();
    _prodWarrantyCtrl.dispose();
    _prodMoqCtrl.dispose();
    _prodDescCtrl.dispose();
    _proNameCtrl.dispose();
    _proSpecCtrl.dispose();
    _proPhoneCtrl.dispose();
    _proCityCtrl.dispose();
    _proExpCtrl.dispose();
    _proChargeCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.error : AppColors.primaryAccent,
      ),
    );
  }

  String _errMsg(Object e) {
    if (e is DioException && e.response?.data is Map) {
      final d = (e.response!.data as Map)['detail'];
      if (d is String) return d;
    }
    return 'Request failed. Please check your details and try again.';
  }

  Future<void> _loadMine() async {
    if (AppConfig.useMockData) return;
    setState(() => _loading = true);
    try {
      final dio = ref.read(dioProvider);
      final sellersRes = await dio.get<List<dynamic>>('/providers/sellers/me');
      final prosRes = await dio.get<List<dynamic>>('/providers/professionals/me');
      final sellers = (sellersRes.data ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();
      final pros =
          (prosRes.data ?? []).whereType<Map<String, dynamic>>().toList();
      if (!mounted) return;
      setState(() {
        _mySellers = sellers;
        _myPros = pros;
        if (_selectedSellerId == null && sellers.isNotEmpty) {
          _selectedSellerId = sellers.first['id']?.toString();
          _productCategory =
              sellers.first['provider_type']?.toString() ?? 'Furniture';
          _syncDefaultUnit(_productCategory);
        }
      });
    } catch (_) {
      // Quietly keep empty state if unauthenticated
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _syncDefaultUnit(String category) {
    if (category == 'Paints') {
      _prodUnitCtrl.text = '4L bucket';
    } else if (category == 'Materials') {
      _prodUnitCtrl.text = 'sqft';
    } else {
      _prodUnitCtrl.text = 'piece';
    }
  }

  Future<void> _submitSeller() async {
    if (_bizNameCtrl.text.trim().length < 2 ||
        _bizEmailCtrl.text.trim().isEmpty ||
        _bizPhoneCtrl.text.trim().length < 10 ||
        _bizCityCtrl.text.trim().isEmpty) {
      _snack('Please fill business name, email, 10-digit phone, and city.',
          isError: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final dio = ref.read(dioProvider);
      final areas = _bizAreasCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final res = await dio.post<Map<String, dynamic>>(
        '/providers/sellers',
        data: {
          'business_name': _bizNameCtrl.text.trim(),
          'provider_type': _sellerType,
          'city': _bizCityCtrl.text.trim(),
          'contact_email': _bizEmailCtrl.text.trim(),
          'phone': _bizPhoneCtrl.text.trim(),
          if (_bizGstCtrl.text.trim().isNotEmpty)
            'gst_number': _bizGstCtrl.text.trim(),
          'service_areas': areas,
        },
      );
      _bizNameCtrl.clear();
      _bizGstCtrl.clear();
      _bizAreasCtrl.clear();
      _selectedSellerId = res.data?['id']?.toString();
      _productCategory = _sellerType;
      _syncDefaultUnit(_sellerType);
      await _loadMine();
      _snack('Store submitted (pending review). You can now list products!');
    } catch (e) {
      _snack(_errMsg(e), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _pickAndUploadProductPhoto() async {
    try {
      final file =
          await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _prodImageBytes = bytes;
        _prodImageName = file.name;
        _uploadingImg = true;
      });
      final lower = file.name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(
          bytes,
          filename: file.name,
          contentType: DioMediaType.parse(mime),
        ),
      });
      final res = await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>('/uploads', data: form);
      setState(() {
        _prodImageStorageKey = res.data?['storage_key']?.toString();
        _uploadingImg = false;
      });
      _snack('Product photo uploaded & validated.');
    } catch (e) {
      setState(() => _uploadingImg = false);
      _snack(_errMsg(e), isError: true);
    }
  }

  Future<void> _openCsvImportDialog() async {
    if (_selectedSellerId == null) {
      _snack('Select or create a store first.', isError: true);
      return;
    }
    final csvCtrl = TextEditingController(
      text: 'name,category,brand,price,unit_label,description,width_cm,depth_cm,height_cm,coverage_sqft,hex_code,color_finish,stock_qty,warranty_months,moq\n'
          'Sample Matte White,Paints,YourBrand,1850,4L bucket,Low-VOC matte wall paint,,,,120,#F3EFE6,Matte,25,36,1',
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) {
        final bottom = MediaQuery.of(sheetCtx).viewInsets.bottom;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bulk CSV Import',
                    style: Theme.of(sheetCtx).textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  'Paste CSV rows (Furniture/Carpets need width_cm & depth_cm; Paints need coverage_sqft).',
                  style: Theme.of(sheetCtx).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: csvCtrl,
                  maxLines: 6,
                  style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    filled: true,
                    fillColor: AppColors.cardBg,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        final csvBytes = Uint8List.fromList(
                          utf8.encode(csvCtrl.text),
                        );
                        final form = FormData.fromMap({
                          'file': MultipartFile.fromBytes(
                            csvBytes,
                            filename: 'catalog.csv',
                            contentType: DioMediaType.parse('text/csv'),
                          ),
                        });
                        final res = await ref.read(dioProvider).post<Map<String, dynamic>>(
                              '/providers/sellers/$_selectedSellerId/products/import-csv',
                              data: form,
                            );
                        final created = res.data?['created_count'] ?? 0;
                        final skipped = res.data?['skipped_count'] ?? 0;
                        ref.invalidate(liveProductsProvider);
                        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        _snack('Imported $created product(s) ($skipped skipped).');
                      } catch (e) {
                        _snack(_errMsg(e), isError: true);
                      }
                    },
                    icon: const Icon(Icons.upload_file_outlined, size: 18),
                    label: const Text('Import CSV Rows'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    csvCtrl.dispose();
  }

  Color? _parseHex(String raw) {
    final s = raw.trim();
    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(s)) return null;
    return Color(int.parse('FF${s.substring(1)}', radix: 16));
  }

  Future<void> _submitProduct() async {
    if (_selectedSellerId == null) {
      _snack('Register a store first in the Store tab.', isError: true);
      return;
    }
    final price = double.tryParse(_prodPriceCtrl.text.trim());
    if (_prodNameCtrl.text.trim().length < 2 ||
        price == null ||
        price <= 0 ||
        _prodDescCtrl.text.trim().length < 5) {
      _snack('Enter product name, valid INR price, and short description.',
          isError: true);
      return;
    }
    final isPaint = _productCategory == 'Paints';
    final needsDims =
        _productCategory == 'Furniture' || _productCategory == 'Carpets';
    final coverage = double.tryParse(_prodCoverageCtrl.text.trim());
    final widthCm = double.tryParse(_prodWidthCtrl.text.trim());
    final depthCm = double.tryParse(_prodDepthCtrl.text.trim());
    final heightCm = double.tryParse(_prodHeightCtrl.text.trim());

    if (isPaint && (coverage == null || coverage <= 0)) {
      _snack('Paint requires coverage sq.ft per coat for accurate estimates.',
          isError: true);
      return;
    }
    if (needsDims && (widthCm == null || depthCm == null)) {
      _snack('Enter Width (cm) and Depth (cm) so room-fit checks work accurately.',
          isError: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      final dio = ref.read(dioProvider);
      await dio.post<Map<String, dynamic>>(
        '/providers/sellers/$_selectedSellerId/products',
        data: {
          'name': _prodNameCtrl.text.trim(),
          'category': _productCategory,
          if (_prodBrandCtrl.text.trim().isNotEmpty)
            'brand': _prodBrandCtrl.text.trim(),
          'price': price,
          'unit_label': _prodUnitCtrl.text.trim().isEmpty
              ? 'piece'
              : _prodUnitCtrl.text.trim(),
          'description': _prodDescCtrl.text.trim(),
          if (widthCm != null && widthCm > 0) 'width_cm': widthCm,
          if (depthCm != null && depthCm > 0) 'depth_cm': depthCm,
          if (heightCm != null && heightCm > 0) 'height_cm': heightCm,
          if (coverage != null && coverage > 0) 'coverage_sqft': coverage,
          if (_prodFinishCtrl.text.trim().isNotEmpty)
            'color_finish': _prodFinishCtrl.text.trim(),
          if (_prodHexCtrl.text.trim().isNotEmpty)
            'hex_code': _prodHexCtrl.text.trim().toUpperCase(),
          if (int.tryParse(_prodStockCtrl.text.trim()) != null)
            'stock_qty': int.parse(_prodStockCtrl.text.trim()),
          if (int.tryParse(_prodWarrantyCtrl.text.trim()) != null)
            'warranty_months': int.parse(_prodWarrantyCtrl.text.trim()),
          if (int.tryParse(_prodMoqCtrl.text.trim()) != null)
            'moq': int.parse(_prodMoqCtrl.text.trim()),
          if (_prodImageStorageKey != null)
            'image_storage_key': _prodImageStorageKey,
        },
      );
      _prodNameCtrl.clear();
      _prodPriceCtrl.clear();
      _prodWidthCtrl.clear();
      _prodDepthCtrl.clear();
      _prodHeightCtrl.clear();
      _prodCoverageCtrl.clear();
      _prodFinishCtrl.clear();
      _prodHexCtrl.clear();
      _prodStockCtrl.clear();
      _prodWarrantyCtrl.clear();
      _prodMoqCtrl.text = '1';
      _prodDescCtrl.clear();
      setState(() {
        _prodImageBytes = null;
        _prodImageName = null;
        _prodImageStorageKey = null;
      });
      ref.invalidate(liveProductsProvider);
      _snack('Product published to catalog with verified dimensions!');
    } catch (e) {
      _snack(_errMsg(e), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitPro() async {
    if (_proNameCtrl.text.trim().length < 2 ||
        _proSpecCtrl.text.trim().length < 3 ||
        _proPhoneCtrl.text.trim().length < 10 ||
        _proCityCtrl.text.trim().isEmpty) {
      _snack('Please fill name, specialization, phone, and service city.',
          isError: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final dio = ref.read(dioProvider);
      await dio.post<Map<String, dynamic>>(
        '/providers/professionals',
        data: {
          'full_name': _proNameCtrl.text.trim(),
          'category': _proCategory,
          'specialization': _proSpecCtrl.text.trim(),
          'phone': _proPhoneCtrl.text.trim(),
          'service_location': _proCityCtrl.text.trim(),
          'experience_years': int.tryParse(_proExpCtrl.text.trim()) ?? 1,
          'consultation_charge': double.tryParse(_proChargeCtrl.text.trim()) ?? 0,
        },
      );
      _proNameCtrl.clear();
      _proSpecCtrl.clear();
      ref.invalidate(liveProfessionalsProvider);
      await _loadMine();
      _snack('Professional profile submitted (pending review).');
    } catch (e) {
      _snack(_errMsg(e), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.primaryBg,
        appBar: AppBar(
          title: const Text('Partner on Chaukath'),
          bottom: const TabBar(
            labelColor: AppColors.primaryAccent,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primaryAccent,
            tabs: [
              Tab(text: 'Store'),
              Tab(text: 'Add Product'),
              Tab(text: 'Professional'),
            ],
          ),
        ),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primaryAccent),
              )
            : TabBarView(
                children: [
                  // Tab 1: Seller / Store onboarding
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'Register your Furniture, Carpet, Paint, Lighting or Material business.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _providerTypes
                            .map((t) => ChoiceChip(
                                  label: Text(t),
                                  selected: _sellerType == t,
                                  onSelected: (_) =>
                                      setState(() => _sellerType = t),
                                ))
                            .toList(),
                      ),
                      const SizedBox(height: 14),
                      _field(_bizNameCtrl, 'Business / Brand Name'),
                      _field(_bizEmailCtrl, 'Business Email',
                          keyboardType: TextInputType.emailAddress),
                      _field(_bizPhoneCtrl, 'Phone (+91)',
                          keyboardType: TextInputType.phone),
                      _field(_bizCityCtrl, 'City'),
                      _field(_bizGstCtrl, 'GST Number (optional)'),
                      _field(_bizAreasCtrl,
                          'Service Areas (comma-separated, optional)'),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _submitting ? null : _submitSeller,
                        child: Text(
                            _submitting ? 'Submitting...' : 'Submit Store'),
                      ),
                      if (_mySellers.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        Text('Your Stores', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        ..._mySellers.map((s) => Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.cardBg,
                                borderRadius:
                                    BorderRadius.circular(AppTokens.radiusMd),
                                boxShadow: AppTokens.cardShadow,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          s['business_name']?.toString() ?? '',
                                          style: theme.textTheme.titleSmall,
                                        ),
                                        Text(
                                          '${s['provider_type']} · ${s['city']}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Chip(
                                    label: Text(
                                      s['is_verified'] == true
                                          ? 'Verified'
                                          : 'Pending review',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ],
                  ),

                  // Tab 2: Add Product with required dimensions / paint coverage
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_mySellers.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.warmTint,
                            borderRadius:
                                BorderRadius.circular(AppTokens.radiusMd),
                          ),
                          child: const Text(
                            'Register a store in the Store tab first to list products.',
                          ),
                        )
                      else ...[
                        DropdownButtonFormField<String>(
                          initialValue: _selectedSellerId,
                          decoration:
                              const InputDecoration(labelText: 'Select Store'),
                          items: _mySellers
                              .map((s) => DropdownMenuItem(
                                    value: s['id'].toString(),
                                    child: Text(
                                        '${s['business_name']} (${s['provider_type']})'),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            setState(() => _selectedSellerId = v);
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _productCategory,
                          decoration:
                              const InputDecoration(labelText: 'Category'),
                          items: _providerTypes
                              .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              _productCategory = v;
                              _syncDefaultUnit(v);
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        _field(_prodNameCtrl, 'Product Name'),
                        _field(_prodBrandCtrl, 'Brand (optional)'),
                        Row(
                          children: [
                            Expanded(
                              child: _field(_prodPriceCtrl, 'Price (INR)',
                                  keyboardType: TextInputType.number),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _field(_prodUnitCtrl, 'Unit (piece / 4L)'),
                            ),
                          ],
                        ),
                        if (_productCategory == 'Paints') ...[
                          _field(_prodCoverageCtrl,
                              'Coverage (sq.ft per coat per pack) *',
                              keyboardType: TextInputType.number),
                        ] else ...[
                          Row(
                            children: [
                              Expanded(
                                child: _field(_prodWidthCtrl, 'Width (cm)*',
                                    keyboardType: TextInputType.number),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _field(_prodDepthCtrl, 'Depth (cm)*',
                                    keyboardType: TextInputType.number),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _field(_prodHeightCtrl, 'Height (cm)',
                                    keyboardType: TextInputType.number),
                              ),
                            ],
                          ),
                        ],
                        _field(_prodFinishCtrl,
                            'Color / Finish (e.g. Matte Warm White)'),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _prodHexCtrl,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  labelText: 'Hex Swatch (#RRGGBB)',
                                  filled: true,
                                  fillColor: AppColors.cardBg,
                                  prefixIcon: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Container(
                                      width: 18,
                                      height: 18,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _parseHex(_prodHexCtrl.text) ??
                                            AppColors.secondaryBg,
                                        border: Border.all(
                                          color: AppColors.borderSubtle,
                                        ),
                                      ),
                                    ),
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusSm,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 11),
                        Row(
                          children: [
                            Expanded(
                              child: _field(_prodStockCtrl, 'Stock Qty',
                                  keyboardType: TextInputType.number),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _field(_prodWarrantyCtrl, 'Warranty (mo)',
                                  keyboardType: TextInputType.number),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _field(_prodMoqCtrl, 'MOQ',
                                  keyboardType: TextInputType.number),
                            ),
                          ],
                        ),
                        // Product Photo Picker
                        Row(
                          children: [
                            if (_prodImageBytes != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  _prodImageBytes!,
                                  width: 56,
                                  height: 56,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _uploadingImg
                                    ? null
                                    : _pickAndUploadProductPhoto,
                                icon: const Icon(Icons.add_photo_alternate_outlined,
                                    size: 18),
                                label: Text(_uploadingImg
                                    ? 'Uploading...'
                                    : (_prodImageName != null
                                        ? 'Change Photo'
                                        : 'Upload Product Photo')),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 11),
                        _field(_prodDescCtrl, 'Short Description', maxLines: 2),
                        const SizedBox(height: 10),
                        ElevatedButton(
                          onPressed: _submitting ? null : _submitProduct,
                          child: Text(_submitting
                              ? 'Publishing...'
                              : 'Publish Product'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _openCsvImportDialog,
                          icon: const Icon(Icons.table_view_outlined, size: 18),
                          label: const Text('Bulk Import via CSV'),
                        ),
                      ],
                    ],
                  ),

                  // Tab 3: Service Professional Onboarding
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        'List yourself as an Interior Designer, Painter, Carpenter, Electrician or Contractor.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _proCategory,
                        decoration:
                            const InputDecoration(labelText: 'Specialty'),
                        items: _proCategories
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _proCategory = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      _field(_proNameCtrl, 'Full Name'),
                      _field(_proSpecCtrl,
                          'Specialization (e.g. Apartment repaint & textures)'),
                      _field(_proPhoneCtrl, 'Phone (+91)',
                          keyboardType: TextInputType.phone),
                      _field(_proCityCtrl, 'Service City'),
                      Row(
                        children: [
                          Expanded(
                            child: _field(_proExpCtrl, 'Experience (yrs)',
                                keyboardType: TextInputType.number),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(_proChargeCtrl, 'Consult Fee (₹)',
                                keyboardType: TextInputType.number),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _submitting ? null : _submitPro,
                        child: Text(_submitting
                            ? 'Submitting...'
                            : 'Submit Pro Profile'),
                      ),
                      if (_myPros.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Text('Your Profiles',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        ..._myPros.map((p) => ListTile(
                              tileColor: AppColors.cardBg,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppTokens.radiusSm),
                              ),
                              title: Text(p['full_name']?.toString() ?? ''),
                              subtitle: Text(
                                  '${p['category']} · ${p['service_location']}'),
                              trailing: Text(
                                p['is_verified'] == true
                                    ? 'Verified'
                                    : 'Pending',
                                style: theme.textTheme.labelSmall,
                              ),
                            )),
                      ],
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: TextField(
        controller: ctrl,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: AppColors.cardBg,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            borderSide: const BorderSide(color: AppColors.borderSubtle),
          ),
        ),
      ),
    );
  }
}
