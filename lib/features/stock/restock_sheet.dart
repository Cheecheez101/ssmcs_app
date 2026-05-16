import 'package:flutter/material.dart';

import '../../core/shop_repository.dart';
import '../../shared/primary_button.dart';

class RestockSheet extends StatefulWidget {
  const RestockSheet({
    super.key,
    required this.item,
    required this.onConfirm,
  });

  final ShopItem item;
  final Future<void> Function(int quantity) onConfirm;

  @override
  State<RestockSheet> createState() => _RestockSheetState();
}

class _RestockSheetState extends State<RestockSheet> {
  final TextEditingController _controller = TextEditingController(text: '1');
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.item.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('Current quantity: ${widget.item.quantity}'),
              const SizedBox(height: 16),
              TextFormField(
                controller: _controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quantity to add'),
                validator: (value) {
                  final parsed = int.tryParse(value ?? '');
                  if (parsed == null || parsed <= 0) {
                    return 'Enter a valid quantity';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: PrimaryButton(
                  label: 'Confirm Restock',
                  icon: Icons.inventory,
                  onPressed: _busy
                      ? () {}
                      : () async {
                          if (!_formKey.currentState!.validate()) {
                            return;
                          }
                          setState(() => _busy = true);
                          await widget.onConfirm(int.parse(_controller.text));
                          if (mounted) {
                            Navigator.of(context).pop(true);
                          }
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
