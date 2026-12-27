import * as SecureStore from "expo-secure-store";

const options: SecureStore.SecureStoreOptions = {
  // Readable while locked after the first unlock, and never copied to another phone.
  keychainAccessible: SecureStore.AFTER_FIRST_UNLOCK_THIS_DEVICE_ONLY,
};

export const storage = {
  get: (key: string) => SecureStore.getItemAsync(key, options),
  set: (key: string, value: string) => SecureStore.setItemAsync(key, value, options),
  remove: (key: string) => SecureStore.deleteItemAsync(key, options),
};
