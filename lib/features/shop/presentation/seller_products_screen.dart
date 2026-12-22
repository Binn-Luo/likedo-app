import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/seller_product_repository.dart';
import '../../../shared/utils/currency_format.dart';

class SellerProductsScreen extends StatefulWidget {
  const SellerProductsScreen({super.key});
  @override
  State<SellerProductsScreen> createState() => _SellerProductsScreenState();
}

class _SellerProductsScreenState extends State<SellerProductsScreen> with AuthSessionAwareState<SellerProductsScreen> {
  final _repo = SellerProductRepository();
  late Future<List<SellerProduct>> _future;
  int _requestGeneration = 0;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    _future = _loadProducts();
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    final nextUserId = change.currentUserId;
    if (nextUserId == _activeUserId) return;
    _activeUserId = nextUserId;
    _requestGeneration++;
    if (!mounted) return;
    setState(() => _future = _loadProducts());
  }

  Future<List<SellerProduct>> _loadProducts() async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    final generation = ++_requestGeneration;
    if (userId == null) return [];
    final rows = await _repo.fetchMine();
    if (!mounted || generation != _requestGeneration ||
        !isCurrentAuthSession(session)) return [];
    return rows;
  }

  Future<void> _reload() async {
    final f = _loadProducts();
    setState(() => _future = f);
    await f;
  }

  @override
  void dispose() {
    _requestGeneration++;
    super.dispose();
  }

  Future<void> _edit({SellerProduct? product}) async {
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;
    final s = AppStrings.of(context); final zh = s.isZh;
    final title = TextEditingController(text: product?.title ?? '');
    final desc = TextEditingController(text: product?.description ?? '');
    final price = TextEditingController(text: product?.price.toString() ?? '');
    final stock = TextEditingController(text: product?.stockQuantity.toString() ?? '0');
    final currency = TextEditingController(text: product?.currency ?? 'USD');
    final image = TextEditingController(text: product?.coverImageUrl ?? '');
    final selectedImages = <XFile>[];
    List<Map<String,dynamic>> categories = [];
    try { categories = await _repo.fetchCategories(); } catch (_) {}
    if (!mounted || !isCurrentAuthSession(session)) {
      for (final c in [title, desc, price, stock, currency, image]) { c.dispose(); }
      return;
    }
    String? categoryId = product?.categoryId;
    if (categoryId == null && categories.isNotEmpty) categoryId = categories.first['id'] as String;
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx,setDialog) => AlertDialog(
        title: Text(product == null ? (zh ? '新增商品' : 'New product') : (zh ? '编辑商品' : 'Edit product')),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          _field(title, zh ? '商品名称' : 'Product title', required: true),
          _field(desc, zh ? '商品介绍' : 'Description', maxLines: 3),
          Row(children: [
            Expanded(child: _field(price, zh ? '价格' : 'Price', required: true, keyboard: TextInputType.numberWithOptions(decimal: true))),
            const SizedBox(width: 8),
            SizedBox(width: 82, child: _field(currency, 'ISO', required: true, maxLength: 3)),
          ]),
          _field(stock, zh ? '可售库存（无规格商品使用，不含已预留订单）' : 'Available stock (no variants; excludes reservations)', required: true, keyboard: TextInputType.number),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              zh
                  ? '待付款订单会从可售库存中预留数量；订单取消或预留超时后，系统会返还数量。这里填写当前可售数量。'
                  : 'Pending checkout orders reserve units from available stock. Cancelled or expired reservations are returned automatically. Enter the currently available quantity.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ),
          _field(image, zh ? '封面图片 URL（可选）' : 'Cover image URL (optional)'),
          if (product?.imageUrls.isNotEmpty == true)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Wrap(
              spacing: 6, runSpacing: 6,
              children: product!.imageUrls.map((url) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.network(url, width: 54, height: 54, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(width: 54, height: 54, child: Icon(Icons.broken_image_outlined)),
                ),
              )).toList(),
            )),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await ImagePicker().pickMultiImage(imageQuality: 85, maxWidth: 2048);
              if (picked.isNotEmpty) setDialog(() => selectedImages.addAll(picked));
            },
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(zh ? '从相册添加商品图片' : 'Add product photos'),
          ),
          if (selectedImages.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: Text(zh ? '待上传：${selectedImages.length} 张' : 'Selected: ${selectedImages.length} images')),
          if (selectedImages.isNotEmpty)
            Wrap(spacing: 6, children: selectedImages.asMap().entries.map((entry) => InputChip(
              label: Text(entry.value.name, overflow: TextOverflow.ellipsis),
              onDeleted: () => setDialog(() => selectedImages.removeAt(entry.key)),
            )).toList()),

          if (categories.isNotEmpty) DropdownButtonFormField<String>(
            value: categoryId, decoration: InputDecoration(labelText: zh ? '商品分类' : 'Category'),
            items: categories.map((c) => DropdownMenuItem(value: c['id'] as String, child: Text(zh ? c['name_zh'] as String : c['name_en'] as String))).toList(),
            onChanged: (v) => setDialog(() => categoryId = v),
          ),
        ])))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx,false), child: Text(zh ? '取消' : 'Cancel')),
          FilledButton(onPressed: () {
            final p = num.tryParse(price.text); final q = int.tryParse(stock.text);
            if ((form.currentState?.validate() ?? false) && p != null && p >= 0 && q != null && q >= 0 && currency.text.trim().length == 3) Navigator.pop(ctx,true);
          }, child: Text(zh ? '保存草稿' : 'Save draft')),
        ],
      ),
    ));
    if (saved == true && mounted && isCurrentAuthSession(session)) {
      try {
        final productId = await _repo.save(id: product?.id, values: {
          'title': title.text.trim(), 'description': desc.text.trim(),
          'price': num.parse(price.text), 'currency': currency.text.trim().toUpperCase(),
          'stock_quantity': int.parse(stock.text), 'cover_image_url': image.text.trim().isEmpty ? null : image.text.trim(),
          'category_id': categoryId,
        });
        if (!mounted || !isCurrentAuthSession(session)) { for (final c in [title,desc,price,stock,currency,image]) { c.dispose(); } return; }
        if (selectedImages.isNotEmpty) {
          final uploadedUrls = await _repo.uploadProductImages(productId: productId, files: selectedImages);
          if (!mounted || !isCurrentAuthSession(session)) { for (final c in [title,desc,price,stock,currency,image]) { c.dispose(); } return; }
          final allImageUrls = [...?product?.imageUrls, ...uploadedUrls];
          await _repo.saveImageUrls(
            productId: productId,
            imageUrls: allImageUrls,
            coverImageUrl: image.text.trim().isEmpty && (product?.coverImageUrl == null || product!.coverImageUrl!.isEmpty)
                ? uploadedUrls.first
                : null,
          );
        }
        if (!mounted || !isCurrentAuthSession(session)) { for (final c in [title,desc,price,stock,currency,image]) { c.dispose(); } return; }
        await _reload();
      } catch (_) { if (mounted && isCurrentAuthSession(session)) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(zh ? '保存失败，请检查商品信息' : 'Could not save product'))); }
    }
    for (final c in [title,desc,price,stock,currency,image]) { c.dispose(); }
  }

  Widget _field(TextEditingController c, String label, {bool required=false, int maxLines=1, int? maxLength, TextInputType? keyboard}) =>
    Padding(padding: const EdgeInsets.only(bottom: 10), child: TextFormField(
      controller:c, maxLines:maxLines, maxLength:maxLength, keyboardType:keyboard,
      decoration:InputDecoration(labelText:label,border:const OutlineInputBorder(),isDense:true),
      validator:required ? (v)=>v==null||v.trim().isEmpty?'':null : null,
    ));

  Future<void> _status(SellerProduct p, String status) async {
    final s = AppStrings.of(context);
    final session = AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) return;
    try {
      await _repo.setStatus(p.id,status);
      if (!mounted || !isCurrentAuthSession(session)) return;
      await _reload();
    }
    catch (_) { if(mounted && isCurrentAuthSession(session)) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s.isZh?'操作失败':'Action failed'))); }
  }

  @override
  Widget build(BuildContext context) {
    final s=AppStrings.of(context); final zh=s.isZh;
    if (!AuthService.instance.isSignedIn) return Scaffold(
      appBar:AppBar(title:Text(zh?'商家商品管理':'Seller products'),actions:[IconButton(tooltip:zh?'订单管理':'Orders',onPressed:()=>context.push('/shop/seller/orders'),icon:const Icon(Icons.receipt_long_outlined))]),
      body:Center(child:FilledButton(onPressed:()=>requireSignIn(context,reason:'seller_products'),child:Text(s.login))),
    );
    return Scaffold(
      appBar:AppBar(
        title:Text(zh?'商家商品管理':'Seller products'),
        actions:[IconButton(tooltip:zh?'订单管理':'Orders',onPressed:()=>context.push('/shop/seller/orders'),icon:const Icon(Icons.receipt_long_outlined))],
      ),
      floatingActionButton:FloatingActionButton.extended(onPressed:()=>_edit(),icon:const Icon(Icons.add),label:Text(zh?'新增商品':'Add product')),
      body:FutureBuilder<List<SellerProduct>>(
        key: ValueKey(AuthService.instance.currentUser?.id),
        future:_future,
        builder:(context,snapshot){
          if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
          if(snapshot.hasError)return Center(child:Text(zh?'商品加载失败':'Could not load products'));
          final rows=snapshot.data??[];
          if(rows.isEmpty)return Center(child:Text(zh?'还没有商品，点击右下角新增':'No products yet. Tap Add product.'));
          return RefreshIndicator(onRefresh:_reload,child:ListView.separated(
            padding:const EdgeInsets.fromLTRB(12,12,12,90),itemCount:rows.length,
            separatorBuilder:(_,__)=>const SizedBox(height:8),
            itemBuilder:(context,index){
              final p=rows[index];
              final statusLabel=p.status=='active'?(zh?'销售中':'Active'):p.status=='archived'?(zh?'已归档':'Archived'):(zh?'草稿':'Draft');
              return Card(child:ListTile(
                leading:SizedBox(width:54,height:54,child:p.coverImageUrl==null?const Icon(Icons.inventory_2_outlined):Image.network(p.coverImageUrl!,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image_outlined))),
                title:Text(p.title,maxLines:2,overflow:TextOverflow.ellipsis),
                subtitle:Text(formatCurrencyAmount(p.price, p.currency, locale: Localizations.localeOf(context).toString())+' · '+(zh?'库存 ':'Stock ')+p.stockQuantity.toString()+' · '+statusLabel),
                onTap:()=>_edit(product:p),
                trailing:PopupMenuButton<String>(
                  onSelected:(v) { if (v == 'variants') { context.push('/shop/seller/${p.id}/variants'); } else { _status(p,v); } },
                  itemBuilder:(_)=>[
                    PopupMenuItem(value:'variants',child:Text(zh?'规格管理':'Manage variants')),
                    if(p.status!='active') PopupMenuItem(value:'active',child:Text(zh?'上架':'Publish')),
                    if(p.status=='active') PopupMenuItem(value:'archived',child:Text(zh?'下架':'Archive')),
                    if(p.status=='archived') PopupMenuItem(value:'draft',child:Text(zh?'转为草稿':'Move to draft')),
                  ],
                ),
              ));
            },
          ));
        },
      ),
    );
  }
}
