import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shop_repository.dart';
import '../../data/providers.dart';
import '../../shared/primary_button.dart';
import '../../shared/scanner_screen.dart';

class AddItemSheet extends ConsumerStatefulWidget {
  const AddItemSheet({
    super.key,
    required this.onSubmit,
    this.item,
  });

  final ShopItem? item;
  final Future<void> Function({
    required String category,
    required String name,
    required String unit,
    required double price,
    required double vatRate,
    required int openingStock,
    String? barcode,
  }) onSubmit;

  @override
  ConsumerState<AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends ConsumerState<AddItemSheet> {
  static const String _createCategoryValue = '__create_category__';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _newCategory;
  late final TextEditingController _price;
  late final TextEditingController _vat;
  late final TextEditingController _stock;
  late final TextEditingController _barcode;
  String _unit = 'pcs';
  String? _selectedCategory;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.item?.name ?? '');
    _newCategory = TextEditingController(text: widget.item?.category ?? '');
    _price = TextEditingController(text: widget.item?.price.toStringAsFixed(2) ?? '');
    _vat = TextEditingController(text: widget.item?.vatRate.toStringAsFixed(0) ?? '16');
    _stock = TextEditingController(text: widget.item?.quantity.toString() ?? '0');
    _barcode = TextEditingController(text: widget.item?.barcode ?? '');
    _unit = widget.item?.unit ?? 'pcs';
    _selectedCategory = widget.item?.category.trim().isNotEmpty == true ? widget.item!.category.trim() : null;
    _name.addListener(_onFieldChanged);
    _newCategory.addListener(_onFieldChanged);
    _price.addListener(_onFieldChanged);
    _vat.addListener(_onFieldChanged);
    _stock.addListener(_onFieldChanged);
    _barcode.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _name.removeListener(_onFieldChanged);
    _newCategory.removeListener(_onFieldChanged);
    _price.removeListener(_onFieldChanged);
    _vat.removeListener(_onFieldChanged);
    _stock.removeListener(_onFieldChanged);
    _barcode.removeListener(_onFieldChanged);
    _name.dispose();
    _newCategory.dispose();
    _price.dispose();
    _vat.dispose();
    _stock.dispose();
    _barcode.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  String? _resolvedCategory(List<String> options) {
    if (_selectedCategory == _createCategoryValue) {
      final value = _newCategory.text.trim();
      return value.isEmpty ? null : value;
    }
    if (_selectedCategory != null && _selectedCategory!.trim().isNotEmpty) {
      return _selectedCategory!.trim();
    }
    if (widget.item?.category.trim().isNotEmpty == true) {
      return widget.item!.category.trim();
    }
    if (options.isNotEmpty) {
      return options.first;
    }
    return _newCategory.text.trim().isEmpty ? null : _newCategory.text.trim();
  }

  void _submit(List<String> categoryOptions) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final category = _resolvedCategory(categoryOptions);
    if (category == null || category.isEmpty) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.onSubmit(
        category: category,
        name: _name.text.trim(),
        unit: _unit,
        price: double.parse(_price.text),
        vatRate: double.parse(_vat.text),
        openingStock: int.parse(_stock.text),
        barcode: _barcode.text.trim().isEmpty ? null : _barcode.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        String message = 'Failed to save item';
        if (e is DioException) {
          if (e.response?.statusCode == 403) {
            message = 'You do not have permission to add or update items';
          } else {
            final data = e.response?.data;
            if (data is Map && data.containsKey('detail')) {
              message = data['detail'].toString();
            }
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red.shade800,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _handleDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Item'),
        content: Text('Are you sure you want to delete "${widget.item!.name}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(shopRepositoryProvider).deleteItem(widget.item!.id);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        String message = 'Failed to delete item';
        if (e is DioException && e.response?.statusCode == 403) {
          message = 'You do not have permission to delete items';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red.shade800,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _scanBarcode() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScannerScreen(title: 'Scan Item Barcode')),
    );
    if (result != null && mounted) {
      setState(() {
        _barcode.text = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final categoryOptions = categoriesAsync.maybeWhen(
      data: (categories) {
        final options = <String>{...categories};
        final currentCategory = widget.item?.category.trim();
        if (currentCategory != null && currentCategory.isNotEmpty) {
          options.add(currentCategory);
        }
        return options.toList()..sort();
      },
      orElse: () {
        final currentCategory = widget.item?.category.trim();
        return currentCategory == null || currentCategory.isEmpty ? <String>[] : <String>[currentCategory];
      },
    );

    if (_selectedCategory == null && categoryOptions.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedCategory == null) {
          setState(() => _selectedCategory = categoryOptions.first);
        }
      });
    }

    final effectiveCategory = _resolvedCategory(categoryOptions);
    final canSubmit =
        !_busy &&
        _name.text.trim().isNotEmpty &&
        _unit.trim().isNotEmpty &&
        double.tryParse(_price.text) != null &&
        effectiveCategory != null &&
        effectiveCategory.isNotEmpty;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(widget.item == null ? 'Add Item' : 'Edit Item', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    if (widget.item != null)
                      IconButton(
                        onPressed: _busy ? null : _handleDelete,
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        tooltip: 'Delete Item',
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                categoriesAsync.when(
                  data: (_) => _CategorySelector(
                    options: categoryOptions,
                    selectedValue: _selectedCategory,
                    onChanged: (value) => setState(() => _selectedCategory = value),
                    createValue: _createCategoryValue,
                    showNewCategoryField: _selectedCategory == _createCategoryValue || categoryOptions.isEmpty,
                    newCategoryController: _newCategory,
                  ),
                  loading: () => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const LinearProgressIndicator(minHeight: 2),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _newCategory,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          hintText: 'Loading categories...',
                        ),
                        validator: (value) {
                          final resolved = value?.trim() ?? '';
                          return resolved.isEmpty ? 'Enter a category' : null;
                        },
                      ),
                      const SizedBox(height: 8),
                      const Text('Existing categories are loading...', style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                  error: (error, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Unable to load existing categories: $error',
                        style: const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _newCategory,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          hintText: 'Type a category name',
                        ),
                        validator: (value) {
                          final resolved = value?.trim() ?? '';
                          return resolved.isEmpty ? 'Enter a category' : null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Item name'),
                  validator: (value) => (value == null || value.trim().isEmpty) ? 'Enter item name' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _barcode,
                        decoration: const InputDecoration(
                          labelText: 'Barcode',
                          hintText: 'Scan or type barcode',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: _scanBarcode,
                      icon: const Icon(Icons.qr_code_scanner),
                      tooltip: 'Scan Barcode',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _unit,
                  items: const [
                    DropdownMenuItem(value: 'pcs', child: Text('pcs')),
                    DropdownMenuItem(value: 'kg', child: Text('kg')),
                    DropdownMenuItem(value: 'box', child: Text('box')),
                  ],
                  onChanged: (value) => setState(() => _unit = value ?? 'pcs'),
                  decoration: const InputDecoration(labelText: 'Unit'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Selling price'),
                  validator: (value) => double.tryParse(value ?? '') == null ? 'Enter a valid price' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _vat,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'VAT rate'),
                  validator: (value) => double.tryParse(value ?? '') == null ? 'Enter a VAT rate' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _stock,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Opening stock quantity'),
                  validator: (value) => int.tryParse(value ?? '') == null ? 'Enter a stock quantity' : null,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: widget.item == null ? 'Add Item' : 'Save Item',
                    icon: Icons.check,
                    onPressed: canSubmit ? () => _submit(categoryOptions) : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategorySelector extends StatelessWidget {
  const _CategorySelector({
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    required this.createValue,
    required this.showNewCategoryField,
    required this.newCategoryController,
  });

  final List<String> options;
  final String? selectedValue;
  final ValueChanged<String?> onChanged;
  final String createValue;
  final bool showNewCategoryField;
  final TextEditingController newCategoryController;

  @override
  Widget build(BuildContext context) {
    final dropdownItems = <DropdownMenuItem<String>>[
      ...options.map((category) => DropdownMenuItem<String>(value: category, child: Text(category))),
      DropdownMenuItem<String>(
        value: createValue,
        child: const Text('+ Create new category'),
      ),
    ];

    final value = (selectedValue != null && (options.contains(selectedValue) || selectedValue == createValue))
        ? selectedValue
        : (options.isNotEmpty ? options.first : createValue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: value,
          items: dropdownItems,
          decoration: const InputDecoration(labelText: 'Category'),
          onChanged: onChanged,
          validator: (selected) {
            if ((selected == null || selected.isEmpty) && newCategoryController.text.trim().isEmpty) {
              return 'Choose or create a category';
            }
            return null;
          },
        ),
        if (showNewCategoryField) ...[
          const SizedBox(height: 12),
          TextFormField(
            controller: newCategoryController,
            decoration: const InputDecoration(
              labelText: 'New category name',
              hintText: 'Enter the category name',
            ),
            validator: (value) => (value == null || value.trim().isEmpty) ? 'Enter a category name' : null,
          ),
        ],
      ],
    );
  }
}
