import { act, createElement } from "react";

import { VisitorCamera } from "../src/features/VisitorCamera";
import "../src/i18n";
import { render } from "./support/render";

let mockGranted = true;
const mockAsk = jest.fn(async () => ({ granted: false }));

jest.mock("expo-router", () => ({ router: {} }));
jest.mock("../src/session", () => ({ api: jest.fn() }));
jest.mock("expo-camera", () => {
  const React = require("react");
  return {
    useCameraPermissions: () => [{ granted: mockGranted }, mockAsk],
    CameraView: ({ ref, onCameraReady }: { ref: { current: unknown }; onCameraReady: () => void }) => {
      React.useEffect(() => {
        ref.current = { takePictureAsync: async () => ({ uri: "file://shot.jpg" }) };
        onCameraReady();
        // eslint-disable-next-line react-hooks/exhaustive-deps
      }, []);
      return null;
    },
  };
});

describe("visitor camera", () => {
  beforeEach(() => {
    mockGranted = true;
    mockAsk.mockClear();
  });

  it("opens by itself when a photo is the next step, and Back closes it", async () => {
    const page = await render(createElement(VisitorCamera, { autoOpen: true, onCaptured: jest.fn() }));
    expect(page.pressable("Back")).toBeTruthy();
    await page.press("Back");
    expect(page.pressable("Back")).toBeFalsy();
    await page.press("Take photo");
    expect(page.pressable("Back")).toBeTruthy();
    await page.unmount();
  });

  it("waits for a tap otherwise, then hands over the photo and closes", async () => {
    const onCaptured = jest.fn();
    const page = await render(createElement(VisitorCamera, { onCaptured }));
    expect(page.pressable("Back")).toBeFalsy();
    await page.press("Take photo");
    const shutter = page.pressables("Take photo").at(-1)!;
    await act(async () => shutter.props.onClick({}));
    expect(onCaptured).toHaveBeenCalledWith("file://shot.jpg");
    expect(page.pressable("Back")).toBeFalsy();
    await page.unmount();
  });

  it("says what to do when the camera is not allowed", async () => {
    mockGranted = false;
    const page = await render(createElement(VisitorCamera, { autoOpen: true, onCaptured: jest.fn() }));
    expect(page.pressable("Back")).toBeFalsy();
    await page.press("Take photo");
    expect(mockAsk).toHaveBeenCalled();
    expect(page.pressable("Back")).toBeFalsy();
    expect(page.text()).toMatch(/camera/i);
    await page.unmount();
  });
});
