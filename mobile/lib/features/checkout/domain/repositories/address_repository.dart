import '../../data/models/address_model.dart';

abstract class AddressRepository {
  Future<List<AddressModel>> getAddresses();

  /// The last saved address list; null when nothing is saved.
  List<AddressModel>? cachedAddresses();

  Future<AddressModel> createAddress(AddressModel address);

  Future<AddressModel> updateAddress(String id, AddressModel address);

  Future<void> deleteAddress(String id);

  Future<AddressModel> setDefault(String id);
}
