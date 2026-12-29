import { File } from "expo-file-system";
import { ImageManipulator, SaveFormat } from "expo-image-manipulator";

/** A small JPEG, quick to send on a weak connection. */
export async function shrink(uri: string): Promise<string> {
  const image = await ImageManipulator.manipulate(uri).resize({ width: 1280 }).renderAsync();
  const saved = await image.saveAsync({ compress: 0.7, format: SaveFormat.JPEG });
  return saved.uri;
}

export function photoForm(uri: string): FormData {
  const form = new FormData();
  // Expo's fetch reads the bytes from a File; the older { uri } form is not supported.
  form.append("file", new File(uri) as unknown as Blob);
  return form;
}
