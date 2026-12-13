import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/app_config.dart';

class OrderRepository {
  Future<List<Map<String, dynamic>>> fetchMyOrders() async {
    if (!AppConfig.supabaseConfigured) return [];
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return [];
    return await Supabase.instance.client
        .from('orders')
        .select('id,order_number,currency,subtotal,tax_total,shipping_total,discount_total,grand_total,order_status,placed_at,order_items(id,product_title_snapshot,variant_title_snapshot,quantity,unit_price,line_total)')
        .eq('customer_id', user.id)
        .order('placed_at', ascending: false)
        .limit(50);
  }
}
