import { Directory, File, Paths } from "expo-file-system";
import { ImageManipulator, SaveFormat } from "expo-image-manipulator";

/** A small JPEG, quick to send on a weak connection. */
export async function shrink(uri: string): Promise<string> {
  const image = await ImageManipulator.manipulate(uri).resize({ width: 1280 }).renderAsync();
  const saved = await image.saveAsync({ compress: 0.7, format: SaveFormat.JPEG });
  return saved.uri;
}

/** Moves a camera shot out of the cache, which the system may empty. */
export async function keepPhoto(uri: string): Promise<string> {
  const folder = new Directory(Paths.document, "gate-photos");
  folder.create({ idempotent: true, intermediates: true });
  const source = new File(await shrink(uri));
  const target = new File(folder, source.name);
  await source.copy(target);
  return target.uri;
}

export function photoForm(uri: string): FormData {
  const form = new FormData();
  // Expo's fetch reads the bytes from a File; the older { uri } form is not supported.
  form.append("file", new File(uri) as unknown as Blob);
  return form;
}

export function deletePhoto(uri: string): void {
  try {
    new File(uri).delete();
  } catch {
    // Already gone.
  }
}
