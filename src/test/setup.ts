import "@testing-library/jest-dom";

Object.defineProperty(window, "matchMedia", {
  writable: true,
  value: (query: string) => ({
    matches: false,
    media: query,
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => {},
  }),
});

// Node 25+ ships its own (empty) localStorage global that hides jsdom's.
Object.defineProperty(globalThis, "localStorage", {
  configurable: true,
  value: (globalThis as any).jsdom.window.localStorage,
});
