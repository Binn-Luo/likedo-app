import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/app_config.dart';
import '../../../core/auth/auth_service.dart';

class CustomerAddress {
  const CustomerAddress({
    required this.id, required this.recipientName, required this.phone,
    required this.countryCode, required this.city, required this.addressLine1,
    this.stateRegion, this.district, this.addressLine2, this.postalCode,
    this.deliveryNotes, required this.isDefault,
  });
  final String id, recipientName, phone, countryCode, city, addressLine1;
  final String? stateRegion, district, addressLine2, postalCode, deliveryNotes;
  final bool isDefault;

  factory CustomerAddress.fromMap(Map<String, dynamic> row) => CustomerAddress(
    id: row['id'] as String,
    recipientName: row['recipient_name'] as String? ?? '',
    phone: row['phone'] as String? ?? '',
    countryCode: (row['country_code'] as String? ?? 'US').trim(),
    city: row['city'] as String? ?? '',
    addressLine1: row['address_line1'] as String? ?? '',
    stateRegion: row['state_region'] as String?,
    district: row['district'] as String?,
    addressLine2: row['address_line2'] as String?,
    postalCode: row['postal_code'] as String?,
    deliveryNotes: row['delivery_notes'] as String?,
    isDefault: row['is_default'] as bool? ?? false,
  );
  Map<String, dynamic> toMap() => {
    'recipient_name': recipientName.trim(), 'phone': phone.trim(),
    'country_code': countryCode.trim().toUpperCase(), 'state_region': stateRegion,
    'city': city.trim(), 'district': district, 'address_line1': addressLine1.trim(),
    'address_line2': addressLine2, 'postal_code': postalCode, 'delivery_notes': deliveryNotes,
  };
}

class AddressRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<CustomerAddress>> fetchAddresses() async {
    if (!AppConfig.supabaseConfigured) return [];
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) return [];
    _ensureCurrentSession(session, user.id);
    final rows = await _client.from('customer_addresses')
      .select('id,recipient_name,phone,country_code,state_region,city,district,address_line1,address_line2,postal_code,delivery_notes,is_default')
      .eq('user_id', user.id)
      .order('is_default', ascending: false).order('updated_at', ascending: false);
    _ensureCurrentSession(session, user.id);
    return rows.map(CustomerAddress.fromMap).toList(growable: false);
  }

  Future<void> saveAddress({String? id, required Map<String, dynamic> values, bool makeDefault = false}) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    String addressId;
    if (id == null) {
      final row = await _client.from('customer_addresses')
        .insert({...values, 'user_id': user.id}).select('id').single();
      _ensureCurrentSession(session, user.id);
      addressId = row['id'] as String;
    } else {
      await _client.from('customer_addresses').update(values)
        .eq('id', id).eq('user_id', user.id);
      _ensureCurrentSession(session, user.id);
      addressId = id;
    }
    if (makeDefault) {
      _ensureCurrentSession(session, user.id);
      await _client.rpc('set_default_customer_address', params: {'target_address_id': addressId});
      _ensureCurrentSession(session, user.id);
    }
  }

  Future<void> setDefault(String id) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    await _client.rpc('set_default_customer_address', params: {'target_address_id': id});
    _ensureCurrentSession(session, user.id);
  }

  Future<void> deleteAddress(String id) async {
    final session = AuthService.instance.sessionSnapshot;
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Sign in required');
    _ensureCurrentSession(session, user.id);
    await _client.from('customer_addresses').delete().eq('id', id).eq('user_id', user.id);
    _ensureCurrentSession(session, user.id);
  }

  void _ensureCurrentSession(AuthSessionSnapshot session, String userId) {
    if (session.userId != userId ||
        !AuthService.instance.isCurrentSession(session)) {
      throw StateError('The signed-in account changed. Please retry.');
    }
  }
}
