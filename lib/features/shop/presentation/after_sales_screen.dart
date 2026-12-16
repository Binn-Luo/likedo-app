import 'package:flutter/material.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/after_sales_repository.dart';

class AfterSalesScreen extends StatefulWidget {
  const AfterSalesScreen({super.key, this.sellerMode = false});

  final bool sellerMode;

  @override
  State<AfterSalesScreen> createState() => _AfterSalesScreenState();
}

class _AfterSalesScreenState extends State<AfterSalesScreen> {
  final _repository = AfterSalesRepository();
  late Future<List<Map<String, dynamic>>> _future;
  final Set<String> _busy = {};
  int _requestGeneration = 0;
  String? _activeUserId;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    AuthService.instance.addListener(_handleAuthChanged);
    _future = _load();
  }

  void _handleAuthChanged() {
    final nextUserId = AuthService.instance.currentUser?.id;
    if (nextUserId == _activeUserId) return;
    _activeUserId = nextUserId;
    _requestGeneration++;
    _busy.clear();
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final userId = AuthService.instance.currentUser?.id;
    final generation = ++_requestGeneration;
    if (userId == null) return [];
    final rows = widget.sellerMode
        ? await _repository.fetchSellerRequests()
        : await _repository.fetchCustomerRequests();
    if (!mounted || generation != _requestGeneration ||
        AuthService.instance.currentUser?.id != userId) return [];
    return rows;
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_handleAuthChanged);
    _requestGeneration++;
    super.dispose();
  }

  String _status(String status, bool zh) {
    const labels = {
      'submitted': ['待商家审核', 'Awaiting seller review'],
      'seller_accepted': ['商家已同意', 'Accepted by seller'],
      'seller_rejected': ['商家已拒绝', 'Rejected by seller'],
      'return_in_transit': ['退货运输中', 'Return in transit'],
      'return_received': ['商家已收货', 'Return received'],
      'approved': ['退款已批准', 'Refund approved'],
      'rejected': ['申请已拒绝', 'Request rejected'],
      'refund_pending': ['退款处理中', 'Refund pending'],
      'refunded': ['已退款', 'Refunded'],
      'closed': ['已关闭', 'Closed'],
      'cancelled': ['已取消', 'Cancelled'],
    };
    return labels[status]?[zh ? 0 : 1] ?? status;
  }

  String _reason(String reason, bool zh) {
    const labels = {
      'damaged': ['商品损坏', 'Damaged item'],
      'not_as_described': ['与描述不符', 'Not as described'],
      'wrong_item': ['发错商品', 'Wrong item'],
      'missing_item': ['商品缺失', 'Missing item'],
      'not_received': ['未收到商品', 'Not received'],
      'changed_mind': ['不再需要', 'Changed my mind'],
      'other': ['其他原因', 'Other'],
    };
    return labels[reason]?[zh ? 0 : 1] ?? reason;
  }

  Future<void> _decide(Map<String, dynamic> request, bool accept) async {
    final zh = AppStrings.of(context).isZh;
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    final id = request['id']?.toString() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(accept
            ? (zh ? '同意售后申请？' : 'Accept after-sales request?')
            : (zh ? '拒绝售后申请？' : 'Reject after-sales request?')),
        content: Text(accept
            ? (zh ? '同意申请不代表已经退款，后续退货和退款仍需完成。' : 'Acceptance does not issue a refund. Return and refund steps remain.')
            : (zh ? '拒绝后，买家会看到申请被拒绝。' : 'The buyer will see that the request was rejected.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(zh ? '返回' : 'Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(zh ? '确认' : 'Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || AuthService.instance.currentUser?.id != userId) return;
    setState(() => _busy.add(id));
    try {
      await _repository.decideAsSeller(requestId: id, accept: accept);
      if (!mounted || AuthService.instance.currentUser?.id != userId) return;
      await _refresh();
    } catch (_) {
      if (mounted && AuthService.instance.currentUser?.id == userId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(zh ? '更新售后申请失败' : 'Could not update request')),
        );
      }
    } finally {
      if (mounted && AuthService.instance.currentUser?.id == userId) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final zh = s.isZh;
    if (!AuthService.instance.isSignedIn) {
      return Scaffold(
        appBar: AppBar(title: Text(zh ? '售后服务' : 'After-sales')),
        body: Center(
          child: FilledButton(
            onPressed: () => requireSignIn(context, reason: 'after_sales'),
            child: Text(s.login),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.sellerMode
            ? (zh ? '售后处理' : 'Seller after-sales')
            : (zh ? '售后申请' : 'My after-sales')),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(zh ? '售后记录加载失败' : 'Could not load requests'));
          }
          final requests = snapshot.data ?? [];
          if (requests.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                children: [
                  const SizedBox(height: 150),
                  const Icon(Icons.support_agent_outlined, size: 52),
                  const SizedBox(height: 12),
                  Center(child: Text(zh ? '暂无售后申请' : 'No after-sales requests')),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: requests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final request = requests[index];
                final id = request['id']?.toString() ?? '';
                final status = request['request_status']?.toString() ?? '';
                final quantity = request['requested_quantity']?.toString() ?? '1';
                final currency = request['currency']?.toString() ?? '';
                final amount = request['requested_amount']?.toString() ?? '0';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                request['request_number']?.toString() ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            Chip(label: Text(_status(status, zh))),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(_reason(request['reason_code']?.toString() ?? '', zh)),
                        Text((zh ? '申请数量：' : 'Quantity: ') + quantity),
                        Text((zh ? '申请金额：' : 'Requested amount: ') + currency + ' ' + amount),
                        if ((request['reason_details']?.toString() ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(request['reason_details'].toString()),
                          ),
                        if ((request['seller_response']?.toString() ?? '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text((zh ? '商家回复：' : 'Seller response: ') + request['seller_response'].toString()),
                          ),
                        if (widget.sellerMode && status == 'submitted')
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton(
                                  onPressed: _busy.contains(id) ? null : () => _decide(request, false),
                                  child: Text(zh ? '拒绝' : 'Reject'),
                                ),
                                FilledButton(
                                  onPressed: _busy.contains(id) ? null : () => _decide(request, true),
                                  child: Text(zh ? '同意' : 'Accept'),
                                ),
                              ],
                            ),
                          ),
                        if (status == 'seller_accepted')
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              zh ? '商家已同意申请，退货寄送及实际退款流程尚未开放。' : 'Seller accepted. Return shipping and actual refund are not enabled yet.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
