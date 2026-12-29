import MaterialCommunityIcons from "@expo/vector-icons/MaterialCommunityIcons";
import { Children, useContext, useRef, useState, type ComponentProps, type ReactNode } from "react";
import {
  ActivityIndicator,
  Image,
  KeyboardAvoidingView,
  Modal,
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
import { dark, radius, RoomyContext, type, usePalette } from "./theme";

export type IconName = ComponentProps<typeof MaterialCommunityIcons>["name"];

/** Always beside words, or on a button with a label of its own, so a screen reader skips it. */
export function Icon({ name, size = 22, color }: { name: IconName; size?: number; color?: string }) {
  const p = usePalette();
  return (
    <MaterialCommunityIcons
      name={name}
      size={size}
      color={color ?? p.muted}
      accessible={false}
      importantForAccessibility="no"
    />
  );
}

type ScreenProps = {
  children: ReactNode;
  refreshing?: boolean;
  onRefresh?: () => void;
  top?: ReactNode;
  bottom?: ReactNode;
  /** The one thing to start from this page, floating over the list. */
  fab?: { label: string; icon: IconName; onPress: () => void };
  /** Stays in sight below a form. */
  footer?: ReactNode;
};

export function Screen({ children, refreshing, onRefresh, top, bottom, fab, footer }: ScreenProps) {
  const p = usePalette();
  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: p.bg }]}>
      {/* Without this the keyboard covers the field being typed in. */}
      <KeyboardAvoidingView behavior="padding" style={styles.fill}>
        {top ? <View style={styles.top}>{top}</View> : null}
        <View style={styles.fill}>
          <ScrollView
            contentContainerStyle={[styles.content, fab && styles.underFab]}
            keyboardShouldPersistTaps="handled"
            refreshControl={
              onRefresh ? (
                <RefreshControl refreshing={refreshing ?? false} onRefresh={onRefresh} />
              ) : undefined
            }
          >
            {children}
          </ScrollView>
          {fab ? (
            <Pressable
              accessibilityRole="button"
              onPress={fab.onPress}
              style={({ pressed }) => [styles.fab, { backgroundColor: pressed ? p.onSoft : p.accent }]}
            >
              <Icon name={fab.icon} color={p.onAccent} />
              <Text style={[styles.buttonText, { color: p.onAccent }]}>{fab.label}</Text>
            </Pressable>
          ) : null}
        </View>
        {footer ? (
          <View style={[styles.footer, { backgroundColor: p.card, borderColor: p.line }]}>{footer}</View>
        ) : null}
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

/** Names a field or a group of choices. */
export function Label({ style, ...props }: TextProps) {
  const p = usePalette();
  return <Text style={[styles.label, { color: p.text }, style]} {...props} />;
}

/** A heading inside a page, with the way to the rest of it on the right. */
export function Section({ title, link }: { title: string; link?: { label: string; onPress: () => void } }) {
  const p = usePalette();
  return (
    <View style={styles.section}>
      <Title style={styles.sectionTitle}>{title}</Title>
      {link ? (
        <Pressable accessibilityRole="link" onPress={link.onPress} style={styles.link}>
          <Text style={[styles.label, { color: p.accent }]}>{link.label}</Text>
        </Pressable>
      ) : null}
    </View>
  );
}

export function IconButton({
  icon,
  label,
  onPress,
  count,
}: {
  icon: IconName;
  label: string;
  onPress: () => void;
  count?: number;
}) {
  const p = usePalette();
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      onPress={onPress}
      style={({ pressed }) => [styles.iconButton, pressed && { backgroundColor: p.raised }]}
    >
      <Icon name={icon} size={24} color={p.text} />
      {count ? (
        <View style={[styles.badge, { backgroundColor: p.danger, borderColor: p.bg }]}>
          <Text maxFontSizeMultiplier={1.2} style={[styles.badgeText, { color: p.onDanger }]}>
            {count > 99 ? "99+" : count}
          </Text>
        </View>
      ) : null}
    </Pressable>
  );
}

/** Rows that belong together, on one surface with a line between them. */
export function Group({ children }: { children: ReactNode }) {
  const p = usePalette();
  return (
    <View style={[styles.group, { backgroundColor: p.card, borderColor: p.line }]}>
      {Children.toArray(children).map((child, i) => (
        <View key={i} style={i > 0 && { borderTopWidth: 1, borderColor: p.line }}>
          {child}
        </View>
      ))}
    </View>
  );
}

/** One line of a Group: an icon, what it says, and where it leads. */
export function Line({ icon, children, onPress }: { icon: IconName; children: ReactNode; onPress?: () => void }) {
  const p = usePalette();
  const inside = (
    <>
      <Icon name={icon} />
      <View style={styles.fill}>{children}</View>
      {onPress ? <Icon name="chevron-right" /> : null}
    </>
  );
  return onPress ? (
    <Pressable
      accessibilityRole="button"
      onPress={onPress}
      style={({ pressed }) => [styles.line, pressed && { backgroundColor: p.raised }]}
    >
      {inside}
    </Pressable>
  ) : (
    <View style={styles.line}>{inside}</View>
  );
}

type ButtonProps = {
  label: string;
  onPress: () => unknown;
  /** "destructive" is a plain button with red text, for what should not stand out. */
  kind?: "primary" | "secondary" | "danger" | "destructive";
  big?: boolean;
  disabled?: boolean;
  grow?: boolean;
  icon?: IconName;
};

/** Stays disabled while its action runs, so a double tap does it once. */
export function Button({ label, onPress, kind = "primary", big, disabled, grow, icon }: ButtonProps) {
  const p = usePalette();
  const roomy = useContext(RoomyContext);
  const running = useRef(false);
  const [busy, setBusy] = useState(false);
  const background = disabled
    ? p.raised
    : kind === "primary" ? p.accent : kind === "danger" ? p.danger : p.card;
  const color = disabled
    ? p.muted
    : kind === "primary" ? p.onAccent : kind === "danger" ? p.onDanger : kind === "destructive" ? p.onDangerSoft : p.text;
  const edge = disabled ? p.line : kind === "secondary" || kind === "destructive" ? p.muted : background;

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
        big && (roomy ? styles.roomyButton : styles.bigButton),
        grow && styles.growButton,
        { backgroundColor: background, borderColor: edge, opacity: busy ? 0.6 : pressed ? 0.8 : 1 },
      ]}
    >
      {icon ? <Icon name={icon} size={20} color={color} /> : null}
      <Text style={[styles.buttonText, big && (roomy ? styles.roomyText : styles.bigText), { color }]}>{label}</Text>
    </Pressable>
  );
}

export function Card({
  children,
  onPress,
  tone,
  footer,
}: {
  children: ReactNode;
  onPress?: () => void;
  tone?: "soft" | "warn" | "danger";
  /** Buttons of a card that can itself be pressed: kept outside, so a screen reader reaches them. */
  footer?: ReactNode;
}) {
  const p = usePalette();
  const background =
    tone === "soft" ? p.soft : tone === "warn" ? p.warn : tone === "danger" ? p.dangerSoft : p.card;
  const style = [styles.card, { backgroundColor: background, borderColor: p.line }];
  if (onPress && footer)
    return (
      <View style={style}>
        <Pressable accessibilityRole="button" onPress={onPress} style={styles.press}>
          {children}
        </Pressable>
        {footer}
      </View>
    );
  return onPress ? (
    <Pressable accessibilityRole="button" onPress={onPress} style={style}>
      {children}
    </Pressable>
  ) : (
    <View style={style}>
      {children}
      {footer}
    </View>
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
  const roomy = useContext(RoomyContext);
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
              big && (roomy ? styles.roomyButton : styles.bigButton),
              { backgroundColor: on ? p.accent : p.card, borderColor: on ? p.accent : p.muted },
            ]}
          >
            <Text style={[styles.buttonText, big && (roomy ? styles.roomyText : styles.bigText), { color: on ? p.onAccent : p.text }]}>
              {option.label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

export function Field({
  label,
  error,
  style,
  onFocus,
  onBlur,
  ...props
}: TextInputProps & { label: string; error?: string | null }) {
  const p = usePalette();
  const [focused, setFocused] = useState(false);
  return (
    <View style={styles.field}>
      <Label>{label}</Label>
      <TextInput
        accessibilityLabel={label}
        placeholderTextColor={p.muted}
        onFocus={(e) => {
          setFocused(true);
          onFocus?.(e);
        }}
        onBlur={(e) => {
          setFocused(false);
          onBlur?.(e);
        }}
        style={[
          styles.input,
          { color: p.text, backgroundColor: p.card, borderColor: p.muted },
          focused && { borderColor: p.accent, borderWidth: 2, paddingHorizontal: 11 },
          props.multiline && styles.multiline,
          style,
        ]}
        {...props}
      />
      <Missing text={error} />
    </View>
  );
}

/** What still has to be filled in, said beside the thing itself. */
export function Missing({ text }: { text?: string | null }) {
  const p = usePalette();
  if (!text) return null;
  return (
    <Text accessibilityLiveRegion="polite" style={[styles.body, { color: p.onDangerSoft }]}>
      {text}
    </Text>
  );
}

const fileOf = (link: string) => link.split("?")[0];

/**
 * A tap shows the photo on the whole screen. Every refresh brings a new signed link to the same
 * file. The first link stays in use, so the photo is not downloaded again; the newest one takes
 * over once it has expired.
 */
export function Photo({
  uri: latest,
  label,
  size = 96,
}: {
  uri: string;
  label: string;
  size?: number | "full";
}) {
  const { t } = useTranslation();
  const [uri, setUri] = useState(latest);
  const [open, setOpen] = useState(false);
  if (fileOf(uri) !== fileOf(latest)) setUri(latest);
  // The development server hands out links without a host.
  const source = { uri: uri.startsWith("/") ? `${API_URL}${uri}` : uri };
  return (
    <>
      <Pressable
        accessibilityRole="imagebutton"
        accessibilityLabel={label}
        onPress={() => setOpen(true)}
        style={size === "full" ? styles.wide : undefined}
      >
        <Image
          onError={() => setUri(latest)}
          accessibilityIgnoresInvertColors
          source={source}
          resizeMode={size === "full" ? "contain" : "cover"}
          style={[
            size === "full" ? styles.fullPhoto : { width: size, height: size },
            { borderRadius: radius.small },
          ]}
        />
      </Pressable>
      {open ? (
        <Modal visible onRequestClose={() => setOpen(false)}>
          <SafeAreaView style={[styles.fill, styles.viewer, { backgroundColor: dark.bg }]}>
            <Image accessibilityLabel={label} source={source} resizeMode="contain" style={styles.fill} />
            <Button label={t("common.close")} onPress={() => setOpen(false)} />
          </SafeAreaView>
        </Modal>
      ) : null}
    </>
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
      {empty && !query.error ? (
        <View style={styles.empty}>
          <Icon name="tray" size={32} />
          <Muted>{t("common.empty")}</Muted>
        </View>
      ) : (
        children
      )}
    </>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  content: { padding: 16, paddingTop: 8, gap: 12 },
  top: { paddingHorizontal: 16, paddingVertical: 8, gap: 8 },
  press: { gap: 6 },
  wide: { alignSelf: "stretch" },
  fullPhoto: { width: "100%", aspectRatio: 1 },
  viewer: { padding: 16, gap: 12 },
  title: { fontFamily: type.heading, fontSize: 21, lineHeight: 30 },
  body: { fontFamily: type.body, fontSize: 16, lineHeight: 24 },
  muted: { fontFamily: type.body, fontSize: 14, lineHeight: 21 },
  strong: { fontFamily: type.bold, fontSize: 16, lineHeight: 24 },
  label: { fontFamily: type.bold, fontSize: 15, lineHeight: 22 },
  section: { flexDirection: "row", alignItems: "center", gap: 12, minHeight: 48, marginTop: 4, marginBottom: -8 },
  sectionTitle: { flex: 1, fontSize: 18, lineHeight: 26 },
  link: { minHeight: 48, justifyContent: "center", paddingLeft: 12 },
  iconButton: { width: 48, height: 48, borderRadius: radius.full, alignItems: "center", justifyContent: "center" },
  badge: {
    position: "absolute",
    top: 3,
    right: 1,
    minWidth: 21,
    height: 21,
    paddingHorizontal: 4,
    borderRadius: radius.full,
    borderWidth: 2,
    alignItems: "center",
    justifyContent: "center",
  },
  badgeText: { fontFamily: type.bold, fontSize: 11, lineHeight: 15 },
  group: { borderRadius: radius.medium, borderWidth: 1, overflow: "hidden" },
  line: { minHeight: 48, flexDirection: "row", alignItems: "center", gap: 12, paddingHorizontal: 14, paddingVertical: 8 },
  empty: { alignItems: "center", gap: 8, paddingVertical: 32 },
  underFab: { paddingBottom: 88 },
  fab: {
    position: "absolute",
    right: 16,
    bottom: 16,
    minHeight: 56,
    flexDirection: "row",
    alignItems: "center",
    gap: 8,
    paddingHorizontal: 20,
    borderRadius: radius.medium,
    elevation: 4,
  },
  footer: { paddingVertical: 12, paddingHorizontal: 16, gap: 8, borderTopWidth: 1 },
  button: {
    minHeight: 48,
    flexDirection: "row",
    gap: 8,
    paddingHorizontal: 16,
    paddingVertical: 8,
    borderRadius: radius.small,
    borderWidth: 1,
    alignItems: "center",
    justifyContent: "center",
  },
  bigButton: { minHeight: 54 },
  growButton: { flex: 1, alignSelf: "stretch" },
  roomyButton: { minHeight: 72, borderRadius: radius.medium },
  buttonText: { fontFamily: type.bold, fontSize: 16, lineHeight: 24, textAlign: "center", flexShrink: 1 },
  bigText: { fontSize: 17, lineHeight: 25 },
  roomyText: { fontSize: 24, lineHeight: 36 },
  card: { borderRadius: radius.medium, borderWidth: 1, padding: 14, gap: 6 },
  row: { flexDirection: "row", gap: 8, alignItems: "center", flexWrap: "wrap" },
  wrap: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  chip: { borderRadius: 8, paddingHorizontal: 8, paddingVertical: 2, alignSelf: "flex-start" },
  chipText: { fontFamily: type.bold, fontSize: 13, lineHeight: 20 },
  choice: {
    minHeight: 48,
    minWidth: 48,
    paddingHorizontal: 16,
    borderRadius: radius.small,
    borderWidth: 1,
    alignItems: "center",
    justifyContent: "center",
  },
  field: { gap: 4 },
  input: {
    fontFamily: type.body,
    fontSize: 16,
    borderWidth: 1,
    borderRadius: radius.small,
    paddingHorizontal: 12,
    minHeight: 50,
  },
  multiline: { minHeight: 100, textAlignVertical: "top", paddingTop: 10 },
});
