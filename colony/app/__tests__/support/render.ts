import { act, type ReactElement } from "react";
import { createRoot, type TestInstance, type TestNode } from "test-renderer";

// Real components, rendered in memory, so a press does what it does on the phone.
(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

export const textOf = (node: TestNode): string =>
  typeof node === "string" ? node : node.children.map(textOf).join("");

const all = (node: TestInstance): TestInstance[] => [
  node,
  ...node.children.flatMap((child) => (typeof child === "string" ? [] : all(child))),
];

export async function render(element: ReactElement) {
  const root = createRoot();
  await act(async () => root.render(element));
  const nodes = () => all(root.container);
  /** The thing with exactly these words (or matching them) that can be pressed. */
  const pressable = (label: string | RegExp) =>
    nodes().find(
      (n) =>
        n.props.onClick &&
        (typeof label === "string"
          ? textOf(n) === label || n.props.accessibilityLabel === label
          : label.test(textOf(n)) ||
            (typeof n.props.accessibilityLabel === "string" &&
              label.test(n.props.accessibilityLabel))),
    );
  const pressables = (label: string) => nodes().filter((n) => n.props.onClick && textOf(n) === label);
  const field = (label: string) => nodes().find((n) => n.props.onChangeText && n.props.accessibilityLabel === label);
  return {
    text: () => nodes().filter((n) => n.type === "Text" && n.parent?.type !== "Text").map(textOf).join("\n"),
    pressable,
    pressables,
    field,
    async rerender(next: ReactElement) {
      await act(async () => root.render(next));
    },
    async unmount() {
      await act(async () => root.unmount());
    },
    async press(label: string) {
      const node = pressable(label);
      if (!node) throw new Error(`nothing to press: ${label}`);
      await act(async () => node.props.onClick({}));
    },
    async type(label: string, value: string) {
      await act(async () => field(label)!.props.onChangeText(value));
    },
  };
}
