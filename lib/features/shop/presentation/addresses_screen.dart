import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/address_repository.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});
  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> with AuthSessionAwareState<AddressesScreen> {
  final _repository = AddressRepository();
  late Future<List<CustomerAddress>> _future;
  bool _busy = false;
  int _requestGeneration = 0;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    _future = _loadAddresses();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _activeUserId) return;
    _activeUserId = nextUserId;
    _requestGeneration++;
    if (!mounted) return;
    setState(() {
      _busy = false;
      _future = _loadAddresses();
    });
  }

  Future<List<CustomerAddress>> _loadAddresses() async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    final generation = ++_requestGeneration;
    if (userId == null) return [];
    final rows = await _repository.fetchAddresses();
    if (!mounted || generation != _requestGeneration ||
        !isCurrentAuthSession(session)) return [];
    return rows;
  }

  Future<void> _reload() async {
    final next = _loadAddresses();
    setState(() => _future = next);
    await next;
  }

  @override
  void dispose() {
    _requestGeneration++;
    super.dispose();
  }

  Future<void> _edit({CustomerAddress? address}) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null || _busy) return;
    final s = AppStrings.of(context);
    final zh = s.isZh;
    final name = TextEditingController(text: address?.recipientName ?? '');
    final phone = TextEditingController(text: address?.phone ?? '');
    final country = TextEditingController(text: address?.countryCode ?? '');
    final region = TextEditingController(text: address?.stateRegion ?? '');
    final city = TextEditingController(text: address?.city ?? '');
    final district = TextEditingController(text: address?.district ?? '');
    final line1 = TextEditingController(text: address?.addressLine1 ?? '');
    final line2 = TextEditingController(text: address?.addressLine2 ?? '');
    final postal = TextEditingController(text: address?.postalCode ?? '');
    final notes = TextEditingController(text: address?.deliveryNotes ?? '');
    bool makeDefault = address?.isDefault ?? false;
    final formKey = GlobalKey<FormState>();
    setState(() => _busy = true);
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(address == null
                ? (zh ? '新增收货地址' : 'Add address')
                : (zh ? '编辑收货地址' : 'Edit address')),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _field(name, zh ? '收件人' : 'Recipient name', required: true),
                      _field(phone, zh ? '联系电话' : 'Phone number', required: true, keyboard: TextInputType.phone),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextFormField(
                          controller: country,
                          maxLength: 2,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: zh ? '国家 / 地区代码（如 CN、US、JP）' : 'Country code (CN, US, JP)',
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          validator: (value) => value == null || value.trim().length != 2
                              ? (zh ? '请输入两位国家代码' : 'Enter a 2-letter country code')
                              : null,
                        ),
                      ),
                      _field(region, zh ? '州 / 省 / 地区' : 'State / Province'),
                      _field(city, zh ? '城市' : 'City', required: true),
                      _field(district, zh ? '区 / 县' : 'District'),
                      _field(line1, zh ? '地址第一行' : 'Address line 1', required: true),
                      _field(line2, zh ? '地址第二行' : 'Address line 2'),
                      _field(postal, zh ? '邮政编码' : 'Postal code'),
                      _field(notes, zh ? '配送备注' : 'Delivery notes'),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: makeDefault,
                        onChanged: (value) => setDialogState(() => makeDefault = value ?? false),
                        title: Text(zh ? '设为默认地址' : 'Set as default'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(zh ? '取消' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    Navigator.pop(dialogContext, true);
                  }
                },
                child: Text(zh ? '保存' : 'Save'),
              ),
            ],
          ),
        ),
      );
      if (result != true || !mounted ||
          AuthService.instance.currentUser?.id != userId) return;
      final existingAddresses = await _repository.fetchAddresses();
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      await _repository.saveAddress(
        id: address?.id,
        values: {
          'recipient_name': name.text,
          'phone': phone.text,
          'country_code': country.text.toUpperCase(),
          'state_region': _nullable(region.text),
          'city': city.text,
          'district': _nullable(district.text),
          'address_line1': line1.text,
          'address_line2': _nullable(line2.text),
          'postal_code': _nullable(postal.text),
          'delivery_notes': _nullable(notes.text),
        },
        makeDefault: makeDefault || (address == null && existingAddresses.isEmpty),
      );
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      await _reload();
    } catch (_) {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '保存失败，请检查地址信息' : 'Could not save address')),
        );
      }
    } finally {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        setState(() => _busy = false);
      }
      for (final controller in [
        name, phone, country, region, city, district, line1, line2, postal, notes,
      ]) {
        controller.dispose();
      }
    }
  }

  String? _nullable(String value) => value.trim().isEmpty ? null : value.trim();

  Widget _field(TextEditingController controller, String label, {bool required = false, TextInputType? keyboard}) =>
    Padding(padding: const EdgeInsets.only(bottom: 10), child: TextFormField(
      controller: controller, keyboardType: keyboard, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
      validator: required ? (value) => value == null || value.trim().isEmpty ? '' : null : null,
    ));

  Future<void> _setDefault(CustomerAddress address) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null || _busy) return;
    setState(() => _busy = true);
    try {
      await _repository.setDefault(address.id);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      await _reload();
    } catch (_) {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).isZh ? '设置默认地址失败' : 'Could not set default address')),
        );
      }
    } finally {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _delete(CustomerAddress address) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null || _busy) return;
    final s = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.isZh ? '删除地址？' : 'Delete address?'),
          content: Text(s.isZh ? '删除后无法用于新的订单配送。' : 'This address will no longer be available for new deliveries.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.isZh ? '取消' : 'Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.isZh ? '删除' : 'Delete')),
          ],
        ),
      );
      if (confirm != true || !mounted ||
          AuthService.instance.currentUser?.id != userId) return;
      await _repository.deleteAddress(address.id);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      await _reload();
    } catch (_) {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.isZh ? '删除失败' : 'Could not delete address')),
        );
      }
    } finally {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (!AuthService.instance.isSignedIn) {
      return Scaffold(appBar: AppBar(title: Text(s.isZh ? '收货地址' : 'Delivery addresses')),
        body: Center(child: FilledButton(onPressed: () => requireSignIn(context, reason: 'addresses'), child: Text(s.login))));
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.isZh ? '收货地址' : 'Delivery addresses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _edit(),
        icon: const Icon(Icons.add), label: Text(s.isZh ? '新增地址' : 'Add address'),
      ),
      body: FutureBuilder<List<CustomerAddress>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Text(s.isZh ? '地址加载失败' : 'Could not load addresses'));
          final addresses = snapshot.data ?? [];
          if (addresses.isEmpty) return Center(child: Text(s.isZh ? '还没有收货地址' : 'No delivery addresses yet'));
          return RefreshIndicator(onRefresh: _reload, child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), itemCount: addresses.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final a = addresses[index];
              final addressText = [a.stateRegion, a.city, a.district, a.addressLine1, a.addressLine2, a.postalCode, a.countryCode]
                .where((part) => part != null && part.trim().isNotEmpty).join(' ');
              return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(a.recipientName + '  ' + a.phone, style: const TextStyle(fontWeight: FontWeight.w600))),
                  if (a.isDefault) Chip(label: Text(s.isZh ? '默认' : 'Default')),
                ]),
                const SizedBox(height: 6),
                Text(addressText),
                if (a.deliveryNotes?.isNotEmpty == true) Text((s.isZh ? '备注：' : 'Notes: ') + a.deliveryNotes!),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (!a.isDefault) TextButton(onPressed: _busy ? null : () => _setDefault(a), child: Text(s.isZh ? '设为默认' : 'Set default')),
                  TextButton(onPressed: _busy ? null : () => _edit(address: a), child: Text(s.isZh ? '编辑' : 'Edit')),
                  IconButton(onPressed: _busy ? null : () => _delete(a), icon: const Icon(Icons.delete_outline)),
                ]),
              ])));
            },
          ));
        },
      ),
    );
  }
}
