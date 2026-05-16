import '../features/auth/auth_provider.dart';

class BackendUser {
  const BackendUser({
    required this.userId,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.isActive,
    required this.isShopAdmin,
    required this.shopId,
  });

  final String userId;
  final String name;
  final String email;
  final String phone;
  final AppRole role;
  final bool isActive;
  final bool isShopAdmin;
  final String shopId;

  factory BackendUser.fromJson(Map<String, dynamic> json) {
    return BackendUser(
      userId: json['id']?.toString() ?? json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      role: AppRole.fromString(json['role']?.toString() ?? 'cashier'),
      isActive: json['is_active'] == true,
      isShopAdmin: json['is_shop_admin'] == true,
      shopId: json['shop_id']?.toString() ?? '',
    );
  }
}
