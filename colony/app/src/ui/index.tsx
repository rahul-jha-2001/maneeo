import { useRef, useState, type ReactNode } from "react";
import {
  ActivityIndicator,
  Image,
  KeyboardAvoidingView,
  Pressable,
  RefreshControl,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
  type TextInputProps,
  type TextProps,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { useTranslation } from "react-i18next";

import { API_URL } from "../config";
import { useErrorText } from "./errors";
import { radius, type, usePalette } from "./theme";

type ScreenProps = {
  children: ReactNode;
  refreshing?: boolean;
  onRefresh?: () => void;
  top?: ReactNode;
  bottom?: ReactNode;
};

export function Screen({ children, refreshing, onRefresh, top, bottom }: ScreenProps) {
  const p = usePalette();
  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: p.bg }]}>
      {/* Without this the keyboard covers the field being typed in. */}
      <KeyboardAvoidingView behavior="padding" style={styles.fill}>
        {top}
        <ScrollView
          contentContainerStyle={styles.content}
          keyboardShouldPersistTaps="handled"
          refreshControl={
            onRefresh ? (
              <RefreshControl refreshing={refreshing ?? false} onRefresh={onRefresh} />
            ) : undefined
          }
        >
          {children}
        </ScrollView>
        {bottom}
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

export function Title({ style, ...props }: TextProps) {
  const p = usePalette();
  return <Text accessibilityRole="header" style={[styles.title, { color: p.text }, style]} {...props} />;
}

export function Body({ style, ...props }: TextProps) {
  const p = usePalette();
  return <Text style={[styles.body, { color: p.text }, style]} {...props} />;
}

export function Muted({ style, ...props }: TextProps) {
  const p = usePalette();
  return <Text style={[styles.muted, { color: p.muted }, style]} {...props} />;
}

export function Strong({ style, ...props }: TextProps) {
  const p = usePalette();
  return <Text style={[styles.strong, { color: p.text }, style]} {...props} />;
}

type ButtonProps = {
  label: string;
  onPress: () => unknown;
  kind?: "primary" | "secondary" | "danger";
  big?: boolean;
  disabled?: boolean;
  grow?: boolean;
};

/** Stays disabled while its action runs, so a double tap does it once. */
export function Button({ label, onPress, kind = "primary", big, disabled, grow }: ButtonProps) {
  const p = usePalette();
  const running = useRef(false);
  const [busy, setBusy] = useState(false);
  const background = kind === "primary" ? p.accent : kind === "danger" ? p.danger : p.raised;
  const color = kind === "primary" ? p.onAccent : kind === "danger" ? p.onDanger : p.text;

  async function press() {
    if (running.current) return;
    running.current = true;
    setBusy(true);
    try {
      await onPress();
    } finally {
      running.current = false;
      setBusy(false);
    }
  }

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled: disabled || busy, busy }}
      disabled={disabled || busy}
      onPress={press}
      style={({ pressed }) => [
        styles.button,
        big && styles.bigButton,
        grow && styles.fill,
        { backgroundColor: background, opacity: disabled || busy ? 0.5 : pressed ? 0.8 : 1 },
      ]}
    >
      <Text style={[styles.buttonText, big && styles.bigText, { color }]}>{label}</Text>
    </Pressable>
  );
}

export function Card({
  children,
  onPress,
  tone,
}: {
  children: ReactNode;
  onPress?: () => void;
  tone?: "soft" | "warn" | "danger";
}) {
  const p = usePalette();
  const background =
    tone === "soft" ? p.soft : tone === "warn" ? p.warn : tone === "danger" ? p.dangerSoft : p.card;
  const style = [styles.card, { backgroundColor: background, borderColor: p.line }];
  return onPress ? (
    <Pressable accessibilityRole="button" onPress={onPress} style={style}>
      {children}
    </Pressable>
  ) : (
    <View style={style}>{children}</View>
  );
}

export function Row({ children }: { children: ReactNode }) {
  return <View style={styles.row}>{children}</View>;
}

export function Chip({ label, tone }: { label: string; tone?: "soft" | "warn" | "danger" }) {
  const p = usePalette();
  const [background, color] =
    tone === "warn"
      ? [p.warn, p.onWarn]
      : tone === "danger"
        ? [p.dangerSoft, p.onDangerSoft]
        : tone === "soft"
          ? [p.soft, p.onSoft]
          : [p.raised, p.text];
  return (
    <View style={[styles.chip, { backgroundColor: background }]}>
      <Text style={[styles.chipText, { color }]}>{label}</Text>
    </View>
  );
}

export function Choices<T extends string | number>({
  options,
  value,
  onChange,
  big,
}: {
  options: { value: T; label: string }[];
  value: T | null;
  onChange: (value: T) => void;
  big?: boolean;
}) {
  const p = usePalette();
  return (
    <View style={styles.wrap}>
      {options.map((option) => {
        const on = option.value === value;
        return (
          <Pressable
            key={option.value}
            accessibilityRole="button"
            accessibilityState={{ selected: on }}
            onPress={() => onChange(option.value)}
            style={[
              styles.choice,
              big && styles.bigButton,
              { backgroundColor: on ? p.accent : p.raised, borderColor: p.line },
            ]}
          >
            <Text style={[styles.buttonText, big && styles.bigText, { color: on ? p.onAccent : p.text }]}>
              {option.label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

export function Field({ label, style, ...props }: TextInputProps & { label: string }) {
  const p = usePalette();
  return (
    <View style={styles.field}>
      <Muted>{label}</Muted>
      <TextInput
        accessibilityLabel={label}
        placeholderTextColor={p.muted}
        style={[
          styles.input,
          { color: p.text, backgroundColor: p.card, borderColor: p.line },
          props.multiline && styles.multiline,
          style,
        ]}
        {...props}
      />
    </View>
  );
}

const fileOf = (link: string) => link.split("?")[0];

/**
 * Every refresh brings a new signed link to the same file. The first link stays in use,
 * so the photo is not downloaded again; the newest one takes over once it has expired.
 */
export function Photo({ uri: latest, size = 96 }: { uri: string; size?: number }) {
  const [uri, setUri] = useState(latest);
  if (fileOf(uri) !== fileOf(latest)) setUri(latest);
  return (
    <Image
      onError={() => setUri(latest)}
      accessibilityIgnoresInvertColors
      // The development server hands out links without a host.
      source={{ uri: uri.startsWith("/") ? `${API_URL}${uri}` : uri }}
      style={{ width: size, height: size, borderRadius: radius.small }}
    />
  );
}

export function ErrorText({ error }: { error: unknown }) {
  const text = useErrorText();
  const p = usePalette();
  if (!error) return null;
  return (
    <Text accessibilityLiveRegion="polite" style={[styles.body, { color: p.onDangerSoft }]}>
      {text(error)}
    </Text>
  );
}

/** Loading, error and empty states for anything fetched. */
export function Loadable({
  query,
  empty,
  children,
}: {
  query: { isPending: boolean; error: unknown; refetch: () => unknown };
  empty?: boolean;
  children: ReactNode;
}) {
  const { t } = useTranslation();
  const p = usePalette();
  if (query.isPending) return <ActivityIndicator color={p.accent} size="large" />;
  return (
    <>
      {query.error ? (
        <Card tone="danger">
          <ErrorText error={query.error} />
          <Button kind="secondary" label={t("common.retry")} onPress={() => query.refetch()} />
        </Card>
      ) : null}
      {empty && !query.error ? <Muted>{t("common.empty")}</Muted> : children}
    </>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  content: { padding: 16, gap: 12 },
  title: { fontFamily: type.heading, fontSize: 22 },
  body: { fontFamily: type.body, fontSize: 17 },
  muted: { fontFamily: type.body, fontSize: 15 },
  strong: { fontFamily: type.bold, fontSize: 17 },
  button: {
    minHeight: 48,
    paddingHorizontal: 18,
    paddingVertical: 10,
    borderRadius: radius.full,
    alignItems: "center",
    justifyContent: "center",
  },
  bigButton: { minHeight: 72, borderRadius: radius.medium },
  buttonText: { fontFamily: type.bold, fontSize: 17, textAlign: "center" },
  bigText: { fontSize: 24 },
  card: { borderRadius: radius.card, borderWidth: 1, padding: 16, gap: 8 },
  row: { flexDirection: "row", gap: 10, alignItems: "center", flexWrap: "wrap" },
  wrap: { flexDirection: "row", flexWrap: "wrap", gap: 10 },
  chip: { borderRadius: radius.full, paddingHorizontal: 12, paddingVertical: 3, alignSelf: "flex-start" },
  chipText: { fontFamily: type.bold, fontSize: 14 },
  choice: {
    minHeight: 48,
    minWidth: 48,
    paddingHorizontal: 16,
    borderRadius: radius.full,
    borderWidth: 1,
    alignItems: "center",
    justifyContent: "center",
  },
  field: { gap: 4 },
  input: {
    fontFamily: type.body,
    fontSize: 18,
    borderWidth: 1,
    borderRadius: radius.small,
    paddingHorizontal: 12,
    minHeight: 50,
  },
  multiline: { minHeight: 100, textAlignVertical: "top", paddingTop: 10 },
});
