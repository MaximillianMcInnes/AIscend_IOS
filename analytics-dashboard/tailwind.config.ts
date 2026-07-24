import type { Config } from "tailwindcss";

const config: Config = {
  content: [
    "./app/**/*.{ts,tsx}",
    "./components/**/*.{ts,tsx}",
    "./lib/**/*.{ts,tsx}"
  ],
  theme: {
    extend: {
      colors: {
        obsidian: "#07080b",
        graphite: "#111318",
        smoke: "#1a1d24",
        platinum: "#f4efe6",
        muted: "#9a958b",
        champagne: "#d9bb7f",
        amberline: "#c79b4a",
        cyanline: "#8bd5ff",
        danger: "#ff6b6b",
        success: "#6fe7a7"
      },
      boxShadow: {
        glow: "0 0 0 1px rgba(217,187,127,.14), 0 24px 90px rgba(0,0,0,.45)"
      },
      fontFamily: {
        sans: ["Inter", "ui-sans-serif", "system-ui", "sans-serif"]
      }
    }
  },
  plugins: []
};

export default config;
