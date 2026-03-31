import type { Config } from "tailwindcss";

const config: Config = {
  content: ["./src/**/*.{js,ts,jsx,tsx,mdx}"],
  theme: {
    extend: {
      colors: {
        dusk: {
          50: "#fbf7f1",
          100: "#f4e7d6",
          200: "#e7ccb0",
          300: "#d4a174",
          400: "#af7150",
          500: "#8a513f",
          600: "#683f36",
          700: "#442c2a",
          800: "#2d1f22",
          900: "#1a1318",
        },
        lake: {
          100: "#d8ebe9",
          300: "#8ab5b0",
          500: "#4e7f7e",
          700: "#315356",
        },
      },
      boxShadow: {
        postcard: "0 18px 45px rgba(52, 35, 30, 0.18)",
        soft: "0 10px 35px rgba(32, 22, 20, 0.12)",
      },
      fontFamily: {
        serifCn: ["'Songti SC'", "'STSong'", "'Noto Serif SC'", "serif"],
        sansCn: ["'Hiragino Sans GB'", "'PingFang SC'", "'Microsoft YaHei'", "sans-serif"],
      },
      backgroundImage: {
        paper:
          "radial-gradient(circle at top, rgba(255,255,255,0.55), transparent 32%), linear-gradient(135deg, rgba(247,237,225,0.95), rgba(228,204,186,0.9))",
        dusk:
          "linear-gradient(160deg, rgba(46,30,34,0.92), rgba(90,62,57,0.8) 35%, rgba(167,112,82,0.72) 60%, rgba(228,211,180,0.82))",
      },
    },
  },
  plugins: [],
};

export default config;
