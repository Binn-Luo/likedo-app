import 'package:flutter/material.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/seller_product_repository.dart';
import '../../../shared/utils/currency_format.dart';

class SellerVariantsScreen extends StatefulWidget {
  const SellerVariantsScreen({super.key, required this.productId});
  final String productId;
  @override
  State<SellerVariantsScreen> createState() => _SellerVariantsScreenState();
}

class _SellerVariantsScreenState extends State<SellerVariantsScreen> with AuthSessionAwareState<SellerVariantsScreen> {
  final _repo = SellerProductRepository();
  late Future<List<SellerProductVariant>> _future;
  int _requestGeneration = 0;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    _future = _loadVariants();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    final nextUserId = change.currentUserId;
    if (nextUserId == _activeUserId) return;
    _activeUserId = nextUserId;
    _requestGeneration++;
    if (!mounted) return;
    setState(() => _future = _loadVariants());
  }

  Future<List<SellerProductVariant>> _loadVariants() async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    final generation = ++_requestGeneration;
    if (userId == null) return [];
    final rows = await _repo.fetchVariants(widget.productId);
    if (!mounted || generation != _requestGeneration ||
        !isCurrentAuthSession(session)) return [];
    return rows;
  }

  Future<void> _reload() async {
    final next = _loadVariants();
    setState(() => _future = next);
    await next;
  }

  @override
  void dispose() {
    _requestGeneration++;
    super.dispose();
  }

  Future<void> _edit({SellerProductVariant? variant}) async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;
    final s = AppStrings.of(context); final zh = s.isZh;
    final title = TextEditingController(text: variant?.title ?? '');
    final sku = TextEditingController(text: variant?.sku ?? '');
    final price = TextEditingController(text: variant?.price?.toString() ?? '');
    final stock = TextEditingController(text: variant?.stockQuantity.toString() ?? '0');
    bool active = variant?.isActive ?? true;
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialog) => AlertDialog(
        title: Text(variant == null ? (zh ? '新增商品规格' : 'Add variant') : (zh ? '编辑商品规格' : 'Edit variant')),
        content: SizedBox(width: 420, child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          _field(title, zh ? '规格名称（如：红色 / XL）' : 'Variant title (e.g. Red / XL)', required: true),
          _field(sku, 'SKU'),
          _field(price, zh ? '规格价格（留空则使用商品价格）' : 'Variant price (blank uses product price)', keyboard: const TextInputType.numberWithOptions(decimal: true)),
          _field(stock, zh ? '可售库存（不含已预留订单）' : 'Available stock (excluding reservations)', required: true, keyboard: TextInputType.number),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              zh
                  ? '创建待付款订单时会从此规格库存中预留数量；订单取消或预留超时后，系统会返还数量。这里填写的是当前可售数量。'
                  : 'Pending checkout orders reserve units from this SKU. Cancelled or expired reservations are returned automatically. Enter the currently available quantity.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: active, onChanged: (v) => setDialog(() => active = v), title: Text(zh ? '规格可售' : 'Available for sale')),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(zh ? '取消' : 'Cancel')),
          FilledButton(onPressed: () {
            final p = price.text.trim().isEmpty ? null : num.tryParse(price.text);
            final q = int.tryParse(stock.text);
            if ((form.currentState?.validate() ?? false) && (price.text.trim().isEmpty || (p != null && p >= 0)) && q != null && q >= 0) Navigator.pop(ctx, true);
          }, child: Text(zh ? '保存' : 'Save')),
        ],
      ),
    ));
    if (saved == true && mounted && isCurrentAuthSession(session)) {
      try {
        await _repo.saveVariant(
          id: variant?.id, productId: widget.productId, title: title.text,
          sku: sku.text, price: price.text.trim().isEmpty ? null : num.parse(price.text),
          stockQuantity: int.parse(stock.text), isActive: active,
        );
        if (!mounted || !isCurrentAuthSession(session)) {
          for (final controller in [title, sku, price, stock]) { controller.dispose(); }
          return;
        }
        await _reload();
      } catch (_) {
        if (mounted && isCurrentAuthSession(session)) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(zh ? '规格保存失败' : 'Could not save variant')));
      }
    }
    for (final controller in [title, sku, price, stock]) { controller.dispose(); }
  }

  Widget _field(TextEditingController controller, String label, {bool required = false, TextInputType? keyboard}) =>
    Padding(padding: const EdgeInsets.only(bottom: 10), child: TextFormField(
      controller: controller, keyboardType: keyboard,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
      validator: required ? (v) => v == null || v.trim().isEmpty ? '' : null : null,
    ));

  Future<void> _delete(SellerProductVariant variant) async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;
    final s = AppStrings.of(context);
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(s.isZh ? '删除规格？' : 'Delete variant?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.isZh ? '取消' : 'Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.isZh ? '删除' : 'Delete')),
      ],
    ));
    if (confirmed != true || !mounted || !isCurrentAuthSession(session)) return;
    try {
      await _repo.deleteVariant(id: variant.id, productId: widget.productId);
      if (!mounted || !isCurrentAuthSession(session)) return;
      await _reload();
    }
    catch (_) { if (mounted && isCurrentAuthSession(session)) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.isZh ? '删除失败' : 'Could not delete variant'))); }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context); final zh = s.isZh;
    if (!AuthService.instance.isSignedIn) return Scaffold(
      appBar: AppBar(title: Text(zh ? '商品规格' : 'Product variants')),
      body: Center(child: FilledButton(onPressed: () => requireSignIn(context, reason: 'seller_variants'), child: Text(s.login))),
    );
    return Scaffold(
      appBar: AppBar(title: Text(zh ? '商品规格管理' : 'Manage variants')),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text(zh ? '新增规格' : 'Add variant')),
      body: FutureBuilder<List<SellerProductVariant>>(
        key: ValueKey(AuthService.instance.currentUser?.id),
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Text(zh ? '规格加载失败' : 'Could not load variants'));
          final variants = snapshot.data ?? [];
          if (variants.isEmpty) return Center(child: Text(zh ? '该商品还没有规格' : 'No variants for this product yet'));
          return RefreshIndicator(onRefresh: _reload, child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), itemCount: variants.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final v = variants[index];
              final priceText = v.price == null ? (zh ? '使用商品价格' : 'Product price') : formatCurrencyAmount(v.price!, v.currency, locale: Localizations.localeOf(context).toString());
              return Card(child: ListTile(
                title: Text(v.title),
                subtitle: Text('${v.sku ?? 'SKU -'} · $priceText · ${zh ? '库存 ' : 'Stock '}${v.stockQuantity} · ${v.isActive ? (zh ? '可售' : 'Active') : (zh ? '停用' : 'Inactive')}'),
                onTap: () => _edit(variant: v),
                trailing: IconButton(onPressed: () => _delete(v), icon: const Icon(Icons.delete_outline)),
              ));
            },
          ));
        },
      ),
    );
  }
}
