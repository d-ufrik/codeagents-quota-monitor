#!/usr/bin/env python3
"""
Generates the self-contained HTML launch/release announcement poster for codeagents-quota-monitor.
Zero external dependencies: inline CSS, inline SVG glyphs, and base64-encoded Retina app screenshot.
Used both locally and inside GitHub Actions CI/CD (.github/workflows/release.yml).
"""
import argparse
import base64
from pathlib import Path


def render_html(version: str, repo: str, b64_png: str) -> str:
    clean_ver = version.lstrip("v")
    display_ver = f"v{clean_ver}"
    raw_install_url = f"https://raw.githubusercontent.com/{repo}/main/install.sh"
    repo_url = f"github.com/{repo}"

    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>codeagents-quota-monitor {display_ver} — Every coding agent quota, one glance away</title>
<style>
  /* Dark is the poster's native look; light overrides follow below. */
  :root{{
    --ground:#0A0B0E; --ink:#F0F2F7; --muted:#878E9E;
    --cyan:#18C8E0; --violet:#8B7BFF; --green:#2DD475; --alert:#F04444;
    --hair:rgba(240,242,247,.12); --hair-2:rgba(240,242,247,.055);
    --card:#12151C; --card-2:#0D0F14; --cmd-bg:#0F1218; --bar-bg:#161922;
    --glow-a:rgba(24,200,224,.15); --glow-b:rgba(139,123,255,.13);
    --mono:ui-monospace,"SF Mono",Menlo,monospace;
    --disp:-apple-system,"Helvetica Neue",Arial,sans-serif;
  }}
  @media (prefers-color-scheme: light){{
    :root{{
      --ground:#F3F5F9; --ink:#141824; --muted:#5A6275;
      --cyan:#087B94; --violet:#5240C4; --green:#158449; --alert:#C92424;
      --hair:rgba(20,24,36,.15); --hair-2:rgba(20,24,36,.05);
      --card:#FFFFFF; --card-2:#E8ECF4; --cmd-bg:#E6EAF3; --bar-bg:#E9EDF5;
      --glow-a:rgba(8,123,148,.11); --glow-b:rgba(82,64,196,.10);
    }}
  }}
  :root[data-theme="dark"]{{
    --ground:#0A0B0E; --ink:#F0F2F7; --muted:#878E9E;
    --cyan:#18C8E0; --violet:#8B7BFF; --green:#2DD475; --alert:#F04444;
    --hair:rgba(240,242,247,.12); --hair-2:rgba(240,242,247,.055);
    --card:#12151C; --card-2:#0D0F14; --cmd-bg:#0F1218; --bar-bg:#161922;
    --glow-a:rgba(24,200,224,.15); --glow-b:rgba(139,123,255,.13);
  }}
  :root[data-theme="light"]{{
    --ground:#F3F5F9; --ink:#141824; --muted:#5A6275;
    --cyan:#087B94; --violet:#5240C4; --green:#158449; --alert:#C92424;
    --hair:rgba(20,24,36,.15); --hair-2:rgba(20,24,36,.05);
    --card:#FFFFFF; --card-2:#E8ECF4; --cmd-bg:#E6EAF3; --bar-bg:#E9EDF5;
    --glow-a:rgba(8,123,148,.11); --glow-b:rgba(82,64,196,.10);
  }}

  *{{box-sizing:border-box}}
  html{{color-scheme:light dark}}
  html,body{{margin:0;height:100%;overflow:hidden;max-width:100%}}
  body{{background:var(--ground); color:var(--ink); font-family:var(--disp);
    -webkit-font-smoothing:antialiased; position:relative}}
  body::before{{content:""; position:fixed; inset:0; z-index:0; pointer-events:none;
    background:
      radial-gradient(1080px 620px at 84% -10%, var(--glow-a), transparent 60%),
      radial-gradient(860px 560px at -8% 112%, var(--glow-b), transparent 56%),
      linear-gradient(var(--hair-2) 1px, transparent 1px) 0 0/46px 46px,
      linear-gradient(90deg,var(--hair-2) 1px, transparent 1px) 0 0/46px 46px;}}

  .perimeter{{position:fixed; inset:14px; z-index:6; pointer-events:none;
    border:1.5px dashed color-mix(in srgb, var(--cyan) 55%, transparent); border-radius:14px;}}
  .perimeter span{{position:absolute; top:-8px; left:26px; background:var(--ground);
    padding:0 8px; font:600 9px/1 var(--mono); letter-spacing:.22em; color:var(--cyan); text-transform:uppercase}}
  .perimeter b{{position:absolute; width:11px; height:11px; border:1.5px solid var(--cyan); opacity:.78}}
  .perimeter b:nth-child(2){{top:-1px;left:-1px;border-right:0;border-bottom:0}}
  .perimeter b:nth-child(3){{top:-1px;right:-1px;border-left:0;border-bottom:0}}
  .perimeter b:nth-child(4){{bottom:-1px;left:-1px;border-right:0;border-top:0}}
  .perimeter b:nth-child(5){{bottom:-1px;right:-1px;border-left:0;border-top:0}}

  .poster{{position:relative; z-index:1; height:100vh; display:flex; flex-direction:column;
    padding:clamp(24px,3.2vh,42px) clamp(28px,4vw,64px)}}

  header{{display:flex; align-items:center; gap:13px; flex:0 0 auto}}
  .mark{{width:32px;height:32px;border-radius:9px; display:grid; place-items:center;
    background:linear-gradient(145deg,#121a24,#0a0d12); border:1px solid rgba(24,200,224,.45);
    box-shadow:0 0 14px rgba(24,200,224,.24)}}
  .mark svg{{width:20px;height:20px}}
  header .name{{font-weight:700; letter-spacing:-.02em; font-size:17px; font-family:var(--mono)}}
  header .pill{{margin-left:auto; font:600 10px/1 var(--mono); letter-spacing:.14em;
    color:var(--green); border:1px solid color-mix(in srgb, var(--green) 45%, transparent);
    background:color-mix(in srgb, var(--green) 10%, transparent);
    padding:7px 11px; border-radius:999px; text-transform:uppercase; display:flex; gap:7px; align-items:center}}
  header .pill i{{width:7px;height:7px;border-radius:50%;background:var(--green);
    box-shadow:0 0 9px var(--green); animation:pulse 2.2s ease-in-out infinite; font-style:normal}}
  @keyframes pulse{{0%,100%{{opacity:1;transform:scale(1)}}50%{{opacity:.45;transform:scale(.7)}}}}

  .hero{{flex:1 1 auto; min-height:0; display:grid; grid-template-columns:1.06fr 0.94fr;
    gap:clamp(22px,3vw,52px); align-items:center}}
  .hero > div{{min-width:0}}

  .eyebrow{{font:600 11px/1 var(--mono); letter-spacing:.26em; text-transform:uppercase; color:var(--cyan); margin-bottom:16px}}
  h1{{margin:0; font-weight:800; letter-spacing:-.035em; line-height:.95;
    font-size:clamp(34px,4.5vw,58px); text-wrap:balance}}
  h1 em{{font-style:normal; background:linear-gradient(100deg,var(--cyan),var(--violet));
    -webkit-background-clip:text; background-clip:text; color:transparent}}
  .lede{{color:var(--muted); font-size:clamp(14px,1.12vw,16.5px); line-height:1.48; max-width:41ch; margin:16px 0 20px}}
  .lede b{{color:var(--ink); font-weight:600}}

  .feats{{list-style:none; margin:0 0 20px; padding:0; display:grid;
    grid-template-columns:1fr 1fr; gap:9px 18px; max-width:540px}}
  .feats li{{font-size:13px; color:var(--ink); display:flex; gap:9px; align-items:center}}
  .feats li::before{{content:""; width:7px;height:7px;border-radius:50%; flex:0 0 auto;
    background:var(--violet); box-shadow:0 0 8px var(--violet)}}
  .feats li:first-child{{color:var(--cyan); font-weight:600}}
  .feats li:first-child::before{{background:var(--cyan); box-shadow:0 0 9px var(--cyan)}}

  .cmd{{display:inline-flex; align-items:flex-start; gap:10px; font:500 11.5px/1.45 var(--mono);
    background:var(--cmd-bg); border:1px solid var(--hair); border-radius:10px; padding:11px 14px; max-width:100%}}
  .cmd .dot{{width:8px;height:8px;border-radius:50%;flex:0 0 auto;margin-top:4px;background:var(--cyan);box-shadow:0 0 10px var(--cyan)}}
  .cmd .os{{color:var(--muted); flex:0 0 auto}}
  .cmd code{{font:inherit; min-width:0; word-break:break-word; overflow-wrap:anywhere}}
  .cmd b{{color:var(--cyan); font-weight:600}}

  /* Right: focal illustration stage — live menu bar icons + real SwiftUI popover */
  .stage{{position:relative; height:100%; min-height:0; display:flex; align-items:center; justify-content:center}}
  .showcase{{position:relative; width:min(100%,440px); display:flex; flex-direction:column; gap:11px; align-items:center}}

  .bar-demo{{width:100%; display:flex; align-items:center; justify-content:space-between; gap:10px;
    background:var(--bar-bg); border:1px solid var(--hair); border-radius:11px; padding:8px 12px;
    box-shadow:0 14px 30px -16px rgba(0,0,0,.5)}}
  .bar-group{{display:flex; align-items:center; gap:8px; min-width:0}}
  .bar-tag{{font:600 9px/1 var(--mono); letter-spacing:.12em; text-transform:uppercase; color:var(--muted)}}
  .bar-sep{{width:1px; height:14px; background:var(--hair)}}
  .alert-chip{{display:inline-flex; align-items:center; gap:5px; padding:4px 8px; border-radius:5px; flex:0 0 auto;
    background:#DC2626; color:#fff; font:700 10px/1 var(--mono); letter-spacing:.03em;
    box-shadow:0 0 14px rgba(220,38,38,.45)}}

  .shot-wrap{{position:relative; display:inline-flex; align-items:center; justify-content:center; max-width:100%}}
  .shot-card{{position:relative; width:fit-content; max-width:100%; border-radius:16px; overflow:hidden;
    background:#121317;
    border:1px solid color-mix(in srgb, var(--cyan) 36%, var(--hair));
    box-shadow:0 36px 72px -26px rgba(0,0,0,.65), 0 0 26px -6px color-mix(in srgb, var(--cyan) 34%, transparent);
    transition:transform .45s cubic-bezier(.2,.8,.2,1), box-shadow .45s cubic-bezier(.2,.8,.2,1)}}
  .shot-card:hover{{transform:translateY(-4px);
    box-shadow:0 42px 80px -24px rgba(0,0,0,.72), 0 0 32px -4px color-mix(in srgb, var(--cyan) 50%, transparent)}}
  .shot-card img{{display:block; width:auto; max-width:100%; height:clamp(310px,58vh,515px)}}

  /* Fixed-dark wax stamp — intentionally dark in both themes */
  .seal{{position:absolute; z-index:5; bottom:-14px; right:-34px; transform:rotate(-7deg);
    width:clamp(84px,7.6vw,100px); aspect-ratio:1; border-radius:50%;
    border:2px solid #18C8E0; box-shadow:0 0 0 5px rgba(24,200,224,.14), 0 12px 30px rgba(0,0,0,.48);
    background:radial-gradient(circle at 38% 30%, #101b24, #080b10);
    display:grid; place-content:center; text-align:center}}
  .seal .flash{{font-size:18px; line-height:1}}
  .seal .t{{font:800 12.5px/1 var(--disp); letter-spacing:.06em; color:#5FE3F5; margin-top:2px}}
  .seal .b{{font:700 6.5px/1.3 var(--mono); letter-spacing:.17em; text-transform:uppercase; color:#8D97AA; margin-top:3px}}

  footer{{flex:0 0 auto; display:flex; align-items:center; gap:12px;
    font:500 11.5px/1 var(--mono); color:var(--muted); padding-top:8px}}
  footer .grow{{flex:1}}
  footer b{{color:var(--ink); font-weight:600}}
  footer u{{text-decoration:none; color:var(--cyan)}}

  @media (max-width:880px){{
    html,body{{overflow:auto}}
    .poster{{height:auto; min-height:100vh}}
    .hero{{grid-template-columns:1fr; gap:26px; padding:18px 0}}
    .feats{{max-width:none}}
    .seal{{bottom:-10px; right:-12px}}
    footer{{flex-wrap:wrap; row-gap:6px}}
  }}
  @media (prefers-reduced-motion:reduce){{*{{animation:none!important; transition:none!important}}}}
</style>
</head>
<body>

<div class="perimeter"><span>Open source · macOS 14+ · SwiftUI · MIT</span><b></b><b></b><b></b><b></b></div>

<div class="poster">
  <header>
    <span class="mark" aria-hidden="true">
      <svg viewBox="0 0 30 18" fill="none">
        <rect x="1" y="1.5" width="28" height="15" rx="3.4" stroke="#18C8E0" stroke-width="1.3"/>
        <line x1="15" y1="3.5" x2="15" y2="14.5" stroke="#18C8E0" stroke-opacity=".38" stroke-width="1"/>
        <rect x="3.2" y="4.2" width="10" height="3.6" rx="1.8" fill="#18C8E0" fill-opacity=".24"/>
        <rect x="3.2" y="4.2" width="5.2" height="3.6" rx="1.8" fill="#18C8E0"/>
        <rect x="16.8" y="4.2" width="10" height="3.6" rx="1.8" fill="#8B7BFF" fill-opacity=".24"/>
        <rect x="16.8" y="4.2" width="8.6" height="3.6" rx="1.8" fill="#8B7BFF"/>
        <rect x="3.2" y="10.2" width="10" height="3.6" rx="1.8" fill="#2DD475"/>
        <rect x="16.8" y="10.2" width="10" height="3.6" rx="1.8" fill="#2DD475"/>
      </svg>
    </span>
    <span class="name">codeagents-quota-monitor</span>
    <span class="pill"><i></i>{display_ver} · Open Source · MIT</span>
  </header>

  <main class="hero">
    <div>
      <div class="eyebrow">Native macOS menu bar · Swift 6 &amp; SwiftUI</div>
      <h1>Every coding agent quota, <em>one glance away.</em></h1>
      <p class="lede"><b>codeagents-quota-monitor</b> reads live <b>5h rolling &amp; weekly limits</b> straight from your local Antigravity, Codex, and Claude CLIs — zero cloud relays, zero API keys, and an instant <b>&le;10%</b> menu bar alert.</p>
      <ul class="feats">
        <li>Signed Universal .dmg &amp; MIT code</li>
        <li>Single Icon or Per-Agent bars</li>
        <li>Instant &le;10% red taskbar alert</li>
        <li>Hover rollover quick-summary</li>
        <li>100% local CLI &amp; JSON-RPC</li>
        <li>Resilient if CLIs are missing</li>
      </ul>
      <div class="cmd"><span class="dot"></span><span class="os">macOS&nbsp;·</span><code>curl -fsSL <b>{raw_install_url}</b> | sh</code></div>
    </div>

    <div class="stage">
      <div class="showcase">
        <div class="bar-demo" aria-label="Menu bar icon modes: Single Icon, Per-Agent, and Critical 10% Alert">
          <div class="bar-group">
            <span class="bar-tag">Single</span>
            <svg width="30" height="18" viewBox="0 0 30 18" fill="none" aria-hidden="true">
              <rect x="1" y="1.5" width="28" height="15" rx="3.4" stroke="currentColor" stroke-opacity=".78" stroke-width="1.1"/>
              <line x1="15" y1="3.4" x2="15" y2="14.6" stroke="currentColor" stroke-opacity=".3" stroke-width=".9"/>
              <rect x="3.2" y="4.2" width="10" height="3.6" rx="1.8" fill="currentColor" fill-opacity=".2"/>
              <rect x="3.2" y="4.2" width="4.8" height="3.6" rx="1.8" fill="currentColor"/>
              <rect x="16.8" y="4.2" width="10" height="3.6" rx="1.8" fill="currentColor" fill-opacity=".2"/>
              <rect x="16.8" y="4.2" width="8.4" height="3.6" rx="1.8" fill="currentColor"/>
              <rect x="3.2" y="10.2" width="10" height="3.6" rx="1.8" fill="currentColor"/>
              <rect x="16.8" y="10.2" width="9.4" height="3.6" rx="1.8" fill="currentColor"/>
            </svg>
            <span class="bar-sep"></span>
            <span class="bar-tag">Per-Agent</span>
            <svg width="68" height="18" viewBox="0 0 68 18" fill="none" aria-hidden="true">
              <text x="0" y="7.5" fill="currentColor" fill-opacity=".8" font-family="ui-monospace,monospace" font-size="6.2" font-weight="700">5h</text>
              <text x="0" y="15.2" fill="currentColor" fill-opacity=".8" font-family="ui-monospace,monospace" font-size="6.2" font-weight="700">7d</text>
              <text x="12" y="12" fill="currentColor" font-family="-apple-system,sans-serif" font-size="8.2" font-weight="800">A</text>
              <rect x="20.5" y="2.8" width="16.5" height="4.6" rx="2" stroke="currentColor" stroke-opacity=".75" stroke-width="1"/>
              <rect x="21.7" y="4" width="7.2" height="2.2" rx="1" fill="currentColor"/>
              <rect x="20.5" y="10.4" width="16.5" height="4.6" rx="2" stroke="currentColor" stroke-opacity=".75" stroke-width="1"/>
              <rect x="21.7" y="11.6" width="12.2" height="2.2" rx="1" fill="currentColor"/>
              <line x1="40.5" y1="3" x2="40.5" y2="15" stroke="currentColor" stroke-opacity=".28" stroke-width=".8"/>
              <text x="43" y="12" fill="currentColor" font-family="-apple-system,sans-serif" font-size="8.2" font-weight="800">C</text>
              <rect x="51" y="2.8" width="16" height="4.6" rx="2" stroke="currentColor" stroke-opacity=".75" stroke-width="1"/>
              <rect x="52.2" y="4" width="13.6" height="2.2" rx="1" fill="currentColor"/>
              <rect x="51" y="10.4" width="16" height="4.6" rx="2" stroke="currentColor" stroke-opacity=".75" stroke-width="1"/>
              <rect x="52.2" y="11.6" width="13.2" height="2.2" rx="1" fill="currentColor"/>
            </svg>
          </div>
          <span class="alert-chip"><span aria-hidden="true">▲</span>AGY 5h 8%</span>
        </div>

        <div class="shot-wrap">
          <div class="shot-card">
            <img src="data:image/png;base64,{b64_png}" alt="codeagents-quota-monitor SwiftUI popover showing Antigravity and Codex 5h and Weekly quotas">
          </div>
          <div class="seal" aria-hidden="true">
            <div>
              <div class="flash">⚡</div>
              <div class="t">{display_ver}</div>
              <div class="b">MIT · SwiftUI</div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </main>

  <footer>
    <span>Universal macOS (Apple Silicon &amp; Intel) · Signed &amp; Notarized · MIT License</span>
    <span class="grow"></span>
    <span>Download &amp; source · <u>{repo_url}</u></span>
  </footer>
</div>

</body>
</html>
"""


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Generate self-contained HTML announcement poster.")
    parser.add_argument("--version", default="0.1.0", help="Release version (e.g. 0.1.0)")
    parser.add_argument("--repo", default="d-ufrik/codeagents-quota-monitor", help="GitHub owner/repo")
    parser.add_argument(
        "--image",
        default=str(root / "docs" / "images" / "popover-overview.png"),
        help="Path to sanitized PNG screenshot to inline as base64",
    )
    parser.add_argument(
        "--output",
        default=str(root / "docs" / "announcement.html"),
        help="Output HTML file path",
    )
    args = parser.parse_args()

    img_path = Path(args.image)
    out_path = Path(args.output)
    b64_png = base64.b64encode(img_path.read_bytes()).decode("ascii")
    html = render_html(version=args.version, repo=args.repo, b64_png=b64_png)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(html, encoding="utf-8")
    print(f"Generated announcement poster ({len(html):,} bytes): {out_path}")


if __name__ == "__main__":
    main()
