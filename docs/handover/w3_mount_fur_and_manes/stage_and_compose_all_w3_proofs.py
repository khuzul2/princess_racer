import argparse
import os
import shutil
from PIL import Image, ImageDraw, ImageFont


def main() -> None:
    here = os.path.dirname(os.path.abspath(__file__))
    default_repo = os.path.abspath(os.path.join(here, "..", "..", ".."))
    ap = argparse.ArgumentParser(description="Stage & compose Ground Trio Hard Gate B Before-vs-After sheets.")
    ap.add_argument("--repo", default=default_repo, help="Repository root path")
    ap.add_argument("--capture-dir", default="", help="render_mount_cards_and_sheets --out-dir (defaults to test_output/w3_ground_trio_gate_b_r3)")
    ap.add_argument("--out-dir", default="", help="Output directory for staged proofs (defaults to test_output/w3_ground_trio_gate_b_r3/staged)")
    args = ap.parse_args()

    repo = os.path.abspath(args.repo)
    trio_dir = os.path.abspath(args.capture_dir) if args.capture_dir else os.path.join(repo, "test_output", "w3_ground_trio_gate_b_r3")
    out_dir = os.path.abspath(args.out_dir) if args.out_dir else os.path.join(trio_dir, "staged")
    os.makedirs(out_dir, exist_ok=True)

    cards_dir = os.path.join(repo, "scenes", "ui", "art", "cards")
    before_dir = os.path.join(here, "approved_benchmarks_and_baselines")
    gate_a_dir = os.path.join(here, "gate_a_approved")

    for mid in ("mount_horse", "mount_unicorn", "mount_kirin"):
        shutil.copy2(os.path.join(cards_dir, f"{mid}.png"), os.path.join(out_dir, f"w3_gate_b_card_{mid}.png"))
        for suf in (
            "bare_body_turntable_1080p60.mp4",
            "bare_body_turntable_1080p60_filmstrip_16f.png",
            "bare_body_turntable_1080p60_filmstrip_16f_4k.png",
            "assembled_quad_1080p60.mp4",
            "assembled_quad_1080p60_filmstrip_16f.png",
            "assembled_quad_1080p60_filmstrip_16f_4k.png",
            "min_clearance_macro.png",
            "min_clearance_macro_b.png",
        ):
            src = os.path.join(trio_dir, f"{mid}_{suf}")
            dst = os.path.join(out_dir, f"w3_gate_b_{mid}_{suf}")
            assert os.path.isfile(src), f"Missing Trio Gate B file: {src}"
            shutil.copy2(src, dst)

    try:
        f_title = ImageFont.truetype("C:/Windows/Fonts/georgia.ttf", 26)
        f_sub = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 18)
    except Exception:
        f_title = ImageFont.load_default()
        f_sub = f_title

    def fit_box(im: Image.Image, w: int, h: int, bg=(22, 14, 26)) -> Image.Image:
        canvas = Image.new("RGB", (w, h), bg)
        sc = min(w / im.width, h / im.height)
        nw, nh = max(1, int(im.width * sc)), max(1, int(im.height * sc))
        rs = im.convert("RGB").resize((nw, nh), Image.Resampling.LANCZOS)
        canvas.paste(rs, ((w - nw) // 2, (h - nh) // 2))
        return canvas

    specs = [
        ("mount_horse", "ROYAL COURSER (mount_horse)", "w3_gate_a_sheet6_horse_turnaround_v4.png"),
        ("mount_unicorn", "STARHORN UNICORN (mount_unicorn)", "w3_gate_a_sheet7_unicorn_turnaround_v3_1798617040716.jpg"),
        ("mount_kirin", "CELESTIAL KIRIN (mount_kirin)", "w3_gate_a_sheet8_kirin_turnaround_v3_1798617133260.jpg"),
    ]

    for mid, label, ref_fn in specs:
        W, H = 2200, 1300
        out = Image.new("RGB", (W, H), (18, 12, 22))
        dr = ImageDraw.Draw(out)
        dr.text((28, 16), f"HARD GATE B — {label}: BEFORE vs. APPROVED GATE A REF vs. ALT FM2 VULKAN FORWARD+", fill=(248, 226, 166), font=f_title)

        pw, ph = 1064, 576
        bef_cand = os.path.join(before_dir, f"{mid}_before.png")
        if not os.path.isfile(bef_cand):
            bef_cand = os.path.join(before_dir, f"baseline_card_{mid}.png")
        im_bef = Image.open(bef_cand)
        im_aft = Image.open(os.path.join(out_dir, f"w3_gate_b_card_{mid}.png"))
        im_ref = Image.open(os.path.join(gate_a_dir, ref_fn))
        im_mac = Image.open(os.path.join(out_dir, f"w3_gate_b_{mid}_min_clearance_macro.png"))
        im_mac_b = Image.open(os.path.join(out_dir, f"w3_gate_b_{mid}_min_clearance_macro_b.png"))

        im_fs4k = Image.open(os.path.join(out_dir, f"w3_gate_b_{mid}_assembled_quad_1080p60_filmstrip_16f_4k.png")).convert("RGB")
        tl_side = im_fs4k.crop((140, 72, 850, 520))

        p1 = Image.new("RGB", (pw, ph), (24, 16, 30))
        p1.paste(fit_box(im_bef, 342, ph - 36), (4, 32))
        p1.paste(fit_box(im_aft, 342, ph - 36), (354, 32))
        p1.paste(fit_box(tl_side, 356, ph - 36), (704, 32))
        d1 = ImageDraw.Draw(p1)
        d1.text((10, 6), "BEFORE (Legacy Fur)", fill=(220, 185, 185), font=f_sub)
        d1.text((358, 6), "AFTER (Alt FM2 Card)", fill=(175, 245, 200), font=f_sub)
        d1.text((708, 6), "Side Profile (Tail & Hooves)", fill=(195, 225, 255), font=f_sub)

        cells = [
            (24, 68, p1, "01. Royal Stables Card (Before vs. Alt FM2) + Full Side Silhouette & Ankle/Hoof Profile"),
            (1112, 68, fit_box(im_ref, pw, ph, (245, 240, 232)), "02. Human-Approved Hard Gate A Reference Sheet"),
            (24, 688, fit_box(im_mac, pw, ph), "03. Alt FM2 Macro A (Profile Head/Locks, X=0 Front Symmetry, Neck/Pommel, Clothed Rider)"),
            (1112, 688, fit_box(im_mac_b, pw, ph), "04. Alt FM2 Macro B (Underbelly Girth Rest & Max Foreleg Fold, Stirrup Boot, Saddle/Croup)"),
        ]
        for x0, y0, pim, cap in cells:
            out.paste(pim, (x0, y0 + 26))
            dr.rectangle([x0 - 1, y0 + 25, x0 + pw, y0 + 26 + ph], outline=(212, 178, 108), width=2)
            dr.text((x0 + 6, y0), cap, fill=(242, 224, 184), font=f_sub)

        dst = os.path.join(out_dir, f"w3_gate_b_{mid}_before_vs_after_fm2.png")
        out.save(dst, "PNG")
        print("Saved", dst)


if __name__ == "__main__":
    main()
