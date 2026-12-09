using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Microsoft.Win32.SafeHandles;

namespace W10SD
{
    // colours, fonts and the design-unit scale (everything is laid out in 96 dpi units and multiplied by F)
    public static class Theme
    {
        public static Color Bg = Color.FromArgb(16, 18, 26);
        public static Color CardLine = Color.FromArgb(58, 255, 255, 255);
        public static Color Field = Color.FromArgb(18, 20, 29);
        public static Color FieldLine = Color.FromArgb(64, 70, 92);
        public static Color Text = Color.FromArgb(236, 239, 247);
        public static Color Dim = Color.FromArgb(146, 154, 174);
        public static Color Accent = Color.FromArgb(99, 102, 241);
        public static Color AccentHi = Color.FromArgb(129, 140, 248);
        public static Color Accent2 = Color.FromArgb(56, 189, 248);
        public static Color Danger = Color.FromArgb(248, 113, 113);
        public static Color Warn = Color.FromArgb(251, 191, 36);
        public static Color Ok = Color.FromArgb(74, 222, 128);
        public static Color MenuBack = Color.FromArgb(30, 33, 46);
        public static Color Disabled = Color.FromArgb(100, 106, 124);
        // colours the controls paint themselves
        public static Color SubText, BtnFill, BtnHot, BtnDown, BtnOff, FieldOff, FieldHot, SegOff, SegOffText, ToggleOff,
            CardFill, CardSheenTop, CardSheenBottom, BackTop, BackBottom, GlowA, GlowB, MenuLine, MenuSel, PrimaryEnd;
        public static bool Light;

        static Theme() { SetPalette(false); }

        // dark (default) or light colours; controls made afterwards use them, Switch recolours the ones already made
        public static void SetPalette(bool light)
        {
            Light = light;
            if (!light)
            {
                Bg = Color.FromArgb(16, 18, 26); CardLine = Color.FromArgb(58, 255, 255, 255);
                Field = Color.FromArgb(18, 20, 29); FieldLine = Color.FromArgb(64, 70, 92);
                Text = Color.FromArgb(236, 239, 247); Dim = Color.FromArgb(146, 154, 174);
                Accent = Color.FromArgb(99, 102, 241); AccentHi = Color.FromArgb(129, 140, 248); Accent2 = Color.FromArgb(56, 189, 248);
                Danger = Color.FromArgb(248, 113, 113); Warn = Color.FromArgb(251, 191, 36); Ok = Color.FromArgb(74, 222, 128);
                MenuBack = Color.FromArgb(30, 33, 46); Disabled = Color.FromArgb(100, 106, 124);
                SubText = Color.FromArgb(200, 206, 222);
                BtnFill = Color.FromArgb(34, 38, 53); BtnHot = Color.FromArgb(44, 49, 67); BtnDown = Color.FromArgb(52, 57, 76); BtnOff = Color.FromArgb(40, 44, 58);
                FieldOff = Color.FromArgb(28, 31, 42); FieldHot = Color.FromArgb(24, 27, 38);
                SegOff = Color.FromArgb(52, 56, 74); SegOffText = Color.FromArgb(170, 176, 194); ToggleOff = Color.FromArgb(70, 74, 96);
                CardFill = Color.FromArgb(150, 14, 16, 26); CardSheenTop = Color.FromArgb(40, 255, 255, 255); CardSheenBottom = Color.FromArgb(6, 255, 255, 255);
                BackTop = Color.FromArgb(26, 28, 58); BackBottom = Color.FromArgb(11, 13, 22);
                GlowA = Color.FromArgb(80, 99, 102, 241); GlowB = Color.FromArgb(60, 56, 189, 248);
                MenuLine = Color.FromArgb(70, 76, 98); MenuSel = Color.FromArgb(62, 68, 104); PrimaryEnd = Color.FromArgb(79, 140, 245);
            }
            else
            {
                Bg = Color.FromArgb(241, 243, 248); CardLine = Color.FromArgb(214, 219, 232);
                Field = Color.FromArgb(255, 255, 255); FieldLine = Color.FromArgb(200, 206, 222);
                Text = Color.FromArgb(24, 27, 38); Dim = Color.FromArgb(98, 106, 126);
                Accent = Color.FromArgb(99, 102, 241); AccentHi = Color.FromArgb(79, 70, 229); Accent2 = Color.FromArgb(2, 132, 199);
                Danger = Color.FromArgb(220, 38, 38); Warn = Color.FromArgb(180, 83, 9); Ok = Color.FromArgb(21, 128, 61);
                MenuBack = Color.FromArgb(255, 255, 255); Disabled = Color.FromArgb(160, 166, 182);
                SubText = Color.FromArgb(78, 86, 108);
                BtnFill = Color.FromArgb(255, 255, 255); BtnHot = Color.FromArgb(238, 240, 251); BtnDown = Color.FromArgb(224, 228, 246); BtnOff = Color.FromArgb(232, 234, 240);
                FieldOff = Color.FromArgb(238, 240, 245); FieldHot = Color.FromArgb(246, 247, 253);
                SegOff = Color.FromArgb(214, 218, 230); SegOffText = Color.FromArgb(108, 114, 134); ToggleOff = Color.FromArgb(188, 193, 210);
                CardFill = Color.FromArgb(190, 255, 255, 255); CardSheenTop = Color.FromArgb(70, 255, 255, 255); CardSheenBottom = Color.FromArgb(0, 255, 255, 255);
                BackTop = Color.FromArgb(232, 234, 252); BackBottom = Color.FromArgb(246, 247, 251);
                GlowA = Color.FromArgb(55, 99, 102, 241); GlowB = Color.FromArgb(45, 56, 189, 248);
                MenuLine = Color.FromArgb(210, 214, 226); MenuSel = Color.FromArgb(228, 231, 251); PrimaryEnd = Color.FromArgb(79, 140, 245);
            }
        }

        private static Color[] Named()
        {
            return new Color[] { Bg, CardLine, Field, FieldLine, Text, Dim, Accent, AccentHi, Accent2, Danger, Warn, Ok, MenuBack, Disabled, FieldOff };
        }

        // changes the palette and recolours the given forms / menus (colours set from the palette are swapped for their new value)
        // (Control[], not object[]: PowerShell would hand over its PSObject wrappers in an object[])
        public static void Switch(bool light, Control[] roots)
        {
            Color[] before = Named();
            SetPalette(light);
            Color[] after = Named();
            Dictionary<int, Color> map = new Dictionary<int, Color>();
            for (int i = 0; i < before.Length; i++) if (!map.ContainsKey(before[i].ToArgb())) map[before[i].ToArgb()] = after[i];
            foreach (Control c in roots)
            {
                if (c == null) continue;
                Recolor(c, map); c.Invalidate(true);
                ToolStrip ts = c as ToolStrip;
                if (ts != null) foreach (ToolStripItem it in ts.Items) it.ForeColor = Swap(it.ForeColor, map);
                Form f = c as Form;
                if (f != null && f.IsHandleCreated) Glass.Refresh(f);
            }
        }

        private static Color Swap(Color c, Dictionary<int, Color> map)
        {
            if (c.A == 0) return c;
            Color n;
            return map.TryGetValue(c.ToArgb(), out n) ? n : c;
        }

        private static void Recolor(Control c, Dictionary<int, Color> map)
        {
            c.BackColor = Swap(c.BackColor, map);
            c.ForeColor = Swap(c.ForeColor, map);
            LinkLabel ll = c as LinkLabel;
            if (ll != null) { ll.LinkColor = Swap(ll.LinkColor, map); ll.ActiveLinkColor = Swap(ll.ActiveLinkColor, map); ll.VisitedLinkColor = Swap(ll.VisitedLinkColor, map); }
            if (c is RichTextBox) Glass.Scroll(c);
            foreach (Control k in c.Controls) Recolor(k, map);
        }

        public const float K = 0.92f;
        public static float F = 1f;
        public static float KF = 1f;
        public static Font Body, Small, Bold, Head, Title, Sub, Icon, IconSmall, Mono;

        [DllImport("user32.dll")] private static extern bool SetProcessDPIAware();
        [DllImport("shell32.dll")] private static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);

        public static void Init(int designW, int designH)
        {
            try { SetProcessDPIAware(); } catch { }
            try { SetCurrentProcessExplicitAppUserModelID("AbdullahErturk.WinBootStudio"); } catch { }
            float dpi = 1f;
            try { using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) dpi = g.DpiX / 96f; } catch { }
            F = dpi * K;
            try
            {
                Rectangle wa = Screen.PrimaryScreen.WorkingArea;
                int chrome = SystemInformation.CaptionHeight + SystemInformation.FrameBorderSize.Height * 2 + 24;
                float fitH = (wa.Height - chrome) / (float)designH;
                float fitW = (wa.Width - 24) / (float)designW;
                if (fitH < F) F = fitH;
                if (fitW < F) F = fitW;
            }
            catch { }
            if (F < 0.6f) F = 0.6f;
            KF = F / dpi;
            Body = Make("Segoe UI", 9.5f * KF, FontStyle.Regular);
            Small = Make("Segoe UI", 8.75f * KF, FontStyle.Regular);
            Bold = Make("Segoe UI Semibold", 9.5f * KF, FontStyle.Regular);
            Head = Make("Segoe UI Semibold", 10.5f * KF, FontStyle.Regular);
            Title = Make("Segoe UI Semibold", 16f * KF, FontStyle.Regular);
            Sub = Make("Segoe UI", 10f * KF, FontStyle.Regular);
            Icon = Make("Segoe MDL2 Assets", 11f * KF, FontStyle.Regular);
            IconSmall = Make("Segoe MDL2 Assets", 7.5f * KF, FontStyle.Regular);
            Mono = Make("Consolas", 9f * KF, FontStyle.Regular);
        }

        public static int Px(double v) { return (int)Math.Round(v * F); }
        public static void Place(Control c, int x, int y, int w, int h) { c.SetBounds(Px(x), Px(y), Px(w), Px(h)); }

        private static Font Make(string name, float size, FontStyle st)
        {
            try { return new Font(name, size, st); }
            catch { return new Font(SystemFonts.DefaultFont.FontFamily, size, st); }
        }

        public static GraphicsPath Round(Rectangle r, int radius)
        {
            GraphicsPath p = new GraphicsPath();
            int d = radius * 2;
            if (d > r.Height) d = r.Height;
            if (d > r.Width) d = r.Width;
            if (d < 2) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        public const TextFormatFlags Center = TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
        public const TextFormatFlags LeftLine = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
    }

    public static class Backdrop
    {
        public static void Draw(Graphics g, Rectangle r)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(r.X, r.Y, Math.Max(2, r.Width), Math.Max(2, r.Height)),
                Theme.BackTop, Theme.BackBottom, 65f))
                g.FillRectangle(b, r);
            Glow(g, new Point(r.Right - Theme.Px(40), r.Y + Theme.Px(30)), Theme.Px(330), Theme.GlowA);
            Glow(g, new Point(r.X + Theme.Px(30), r.Bottom - Theme.Px(20)), Theme.Px(300), Theme.GlowB);
        }

        private static void Glow(Graphics g, Point c, int radius, Color col)
        {
            using (GraphicsPath p = new GraphicsPath())
            {
                p.AddEllipse(c.X - radius, c.Y - radius, radius * 2, radius * 2);
                using (PathGradientBrush b = new PathGradientBrush(p))
                {
                    b.CenterColor = col;
                    b.SurroundColors = new Color[] { Color.FromArgb(0, col) };
                    g.FillPath(b, p);
                }
            }
        }
    }

    // dark title bar (Windows 10 2004+) and the system backdrop on Windows 11 22H2+
    public static class Glass
    {
        [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);
        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] private static extern int SetWindowTheme(IntPtr h, string app, string id);

        // scroll bars of text boxes in the colours of the theme
        public static void DarkScroll(Control c)
        {
            c.HandleCreated += delegate { Scroll(c); };
            if (c.IsHandleCreated) Scroll(c);
        }
        public static void Scroll(Control c)
        {
            if (!c.IsHandleCreated) return;
            try { SetWindowTheme(c.Handle, Theme.Light ? "Explorer" : "DarkMode_Explorer", null); } catch { }
        }

        public static void Apply(IntPtr h)
        {
            try
            {
                Version v = Environment.OSVersion.Version;
                if (v.Major < 10) return;
                int dark = Theme.Light ? 0 : 1;
                if (DwmSetWindowAttribute(h, 20, ref dark, 4) != 0) DwmSetWindowAttribute(h, 19, ref dark, 4);
                if (v.Build >= 22621) { int t = 3; DwmSetWindowAttribute(h, 38, ref t, 4); }
            }
            catch { }
        }

        [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();

        // after a theme change: new title bar colour, painted now (the title bar is only redrawn on activation)
        public static void Refresh(Form f)
        {
            Apply(f.Handle);
            try
            {
                bool active = GetForegroundWindow() == f.Handle;
                SendMessage(f.Handle, 0x0086, new IntPtr(active ? 0 : 1), IntPtr.Zero);   // WM_NCACTIVATE
                SendMessage(f.Handle, 0x0086, new IntPtr(active ? 1 : 0), IntPtr.Zero);
            }
            catch { }
        }
    }

    // window icon: gradient tile with a USB stick
    public static class AppIcon
    {
        [DllImport("user32.dll")] private static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        private static IntPtr small = IntPtr.Zero, big = IntPtr.Zero;

        public static void DrawTile(Graphics g, Rectangle r)
        {
            GraphicsState st = g.Save();
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TranslateTransform(r.X, r.Y);
            g.ScaleTransform(r.Width / 28f, r.Height / 28f);
            Rectangle tile = new Rectangle(0, 0, 28, 28);
            using (GraphicsPath p = Theme.Round(tile, 8))
            using (LinearGradientBrush b = new LinearGradientBrush(tile, Theme.Accent, Theme.Accent2, 45f))
                g.FillPath(b, p);
            using (Pen pen = new Pen(Color.White, 1.8f))
            {
                g.DrawRectangle(pen, 11f, 4.5f, 6f, 5f);
                using (GraphicsPath body = Theme.Round(new Rectangle(8, 9, 12, 15), 3)) g.DrawPath(pen, body);
            }
            using (SolidBrush w = new SolidBrush(Color.White))
            {
                g.FillRectangle(w, 12.5f, 6f, 1.2f, 1.6f);
                g.FillRectangle(w, 14.4f, 6f, 1.2f, 1.6f);
                g.FillEllipse(w, 12.4f, 17.5f, 3.2f, 3.2f);
            }
            g.Restore(st);
        }

        private static IntPtr Make(int px)
        {
            using (Bitmap bmp = new Bitmap(px, px, PixelFormat.Format32bppArgb))
            {
                using (Graphics g = Graphics.FromImage(bmp)) { g.Clear(Color.Transparent); DrawTile(g, new Rectangle(0, 0, px, px)); }
                return bmp.GetHicon();
            }
        }

        public static void Apply(Form f)
        {
            try
            {
                if (small == IntPtr.Zero) small = Make(Math.Max(16, SystemInformation.SmallIconSize.Width));
                if (big == IntPtr.Zero) big = Make(Math.Max(32, SystemInformation.IconSize.Width));
                f.Icon = Icon.FromHandle(big);
                SendMessage(f.Handle, 0x80, IntPtr.Zero, small);
                SendMessage(f.Handle, 0x80, new IntPtr(1), big);
            }
            catch { }
        }
    }

    public class DarkColors : ProfessionalColorTable
    {
        public override Color ToolStripDropDownBackground { get { return Theme.MenuBack; } }
        public override Color ImageMarginGradientBegin { get { return Theme.MenuBack; } }
        public override Color ImageMarginGradientMiddle { get { return Theme.MenuBack; } }
        public override Color ImageMarginGradientEnd { get { return Theme.MenuBack; } }
        public override Color MenuBorder { get { return Theme.MenuLine; } }
        public override Color MenuItemBorder { get { return Theme.AccentHi; } }
        public override Color MenuItemSelected { get { return Theme.MenuSel; } }
        public override Color MenuItemSelectedGradientBegin { get { return Theme.MenuSel; } }
        public override Color MenuItemSelectedGradientEnd { get { return Theme.MenuSel; } }
        public override Color CheckBackground { get { return Theme.Accent; } }
        public override Color CheckSelectedBackground { get { return Theme.Accent; } }
        public override Color CheckPressedBackground { get { return Theme.Accent; } }
        public override Color SeparatorDark { get { return Theme.MenuLine; } }
        public override Color SeparatorLight { get { return Theme.MenuBack; } }

        public static ContextMenuStrip NewMenu()
        {
            ContextMenuStrip m = new ContextMenuStrip();
            m.Renderer = new ToolStripProfessionalRenderer(new DarkColors());
            m.BackColor = Theme.MenuBack;
            m.ForeColor = Theme.Text;
            m.Font = Theme.Body;
            m.ShowImageMargin = false;
            m.ShowCheckMargin = true;
            return m;
        }
    }

    // window with the gradient backdrop and (optionally) the icon + title + subtitle header
    public class AppForm : Form
    {
        private string title = "", subtitle = "";
        public bool Header = true;
        public int SubtitleRight = 0;      // design units; 0 = up to the right edge

        public AppForm()
        {
            Font = Theme.Body;
            ForeColor = Theme.Text;
            BackColor = Theme.Bg;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.None;
            DoubleBuffered = true;
            KeyPreview = true;
            SetStyle(ControlStyles.ResizeRedraw, true);
        }

        public string Title { get { return title; } set { title = value ?? ""; Invalidate(); } }
        public string Subtitle { get { return subtitle; } set { subtitle = value ?? ""; Invalidate(); } }

        public void SetDesignSize(int w, int h) { ClientSize = new Size(Theme.Px(w), Theme.Px(h)); }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            Glass.Apply(Handle);
            AppIcon.Apply(this);
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            AppIcon.Apply(this);
            try { TopMost = true; TopMost = false; Activate(); } catch { }
        }

        protected override void OnPaintBackground(PaintEventArgs e) { Backdrop.Draw(e.Graphics, ClientRectangle); }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            if (!Header) return;
            Graphics g = e.Graphics;
            AppIcon.DrawTile(g, new Rectangle(Theme.Px(22), Theme.Px(22), Theme.Px(32), Theme.Px(32)));
            int right = SubtitleRight > 0 ? Theme.Px(SubtitleRight) : ClientSize.Width - Theme.Px(20);
            int x = Theme.Px(66);
            TextRenderer.DrawText(g, title, Theme.Title, new Rectangle(x, Theme.Px(12), Math.Max(10, right - x), Theme.Px(32)), Theme.Text, Theme.LeftLine);
            TextRenderer.DrawText(g, subtitle, Theme.Sub, new Rectangle(x + Theme.Px(2), Theme.Px(42), Math.Max(10, right - x), Theme.Px(22)), Theme.SubText, Theme.LeftLine);
        }
    }

    // frosted card with an optional title
    public class Card : Panel
    {
        private string title = "";
        public Card()
        {
            SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = Color.Transparent;
            ForeColor = Theme.Text;
            Font = Theme.Body;
        }
        public string Title { get { return title; } set { title = value ?? ""; Invalidate(); } }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (GraphicsPath p = Theme.Round(r, Theme.Px(14)))
            {
                using (SolidBrush b = new SolidBrush(Theme.CardFill)) g.FillPath(b, p);
                using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(0, 0, Math.Max(2, Width), Math.Max(2, Height)),
                    Theme.CardSheenTop, Theme.CardSheenBottom, 90f))
                    g.FillPath(b, p);
                using (Pen pen = new Pen(Theme.CardLine)) g.DrawPath(pen, p);
            }
            if (title.Length > 0)
            {
                Rectangle pill = new Rectangle(Theme.Px(18), Theme.Px(16), Math.Max(2, Theme.Px(4)), Theme.Px(16));
                using (GraphicsPath p = Theme.Round(pill, Math.Max(1, pill.Width / 2)))
                using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(pill.X, pill.Y, pill.Width, pill.Height + 1), Theme.Accent2, Theme.Accent, 90f))
                    g.FillPath(b, p);
                TextRenderer.DrawText(g, title, Theme.Head, new Rectangle(Theme.Px(30), Theme.Px(12), Width - Theme.Px(44), Theme.Px(24)), Theme.Text, Theme.LeftLine);
            }
        }
    }

    public class FlatButton : Control
    {
        private bool hot, down, primary;
        public FlatButton()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.Selectable | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
            Font = Theme.Bold;
            Cursor = Cursors.Hand;
            TabStop = true;
        }
        public bool Primary { get { return primary; } set { primary = value; Invalidate(); } }

        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
        protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) { down = true; Focus(); Invalidate(); } base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) { OnClick(EventArgs.Empty); e.Handled = true; }
            base.OnKeyDown(e);
        }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            Color fill, line, fore;
            if (!Enabled) { fill = Theme.BtnOff; line = fill; fore = Theme.Disabled; }
            else if (primary) { fill = down ? Theme.Accent : (hot ? Theme.AccentHi : Theme.Accent); line = Theme.AccentHi; fore = Color.White; }
            else
            {
                fill = down ? Theme.BtnDown : (hot ? Theme.BtnHot : Theme.BtnFill);
                line = Theme.CardLine; fore = Theme.Text;
            }
            using (GraphicsPath p = Theme.Round(r, Theme.Px(9)))
            {
                if (primary && Enabled)
                {
                    using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(0, 0, Math.Max(2, Width), Math.Max(2, Height)),
                        down ? Theme.Accent : (hot ? Theme.AccentHi : Theme.Accent), Theme.PrimaryEnd, 0f))
                        g.FillPath(b, p);
                }
                else using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p);
                using (Pen pen = new Pen(Focused ? Theme.Accent2 : line)) g.DrawPath(pen, p);
            }
            TextRenderer.DrawText(g, Text, Font, new Rectangle(0, 0, Width, Height), fore, Theme.Center);
        }
    }

    // text box inside a rounded frame
    public class Field : Control
    {
        public TextBox Box;
        private bool focus;
        public Field()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
            Box = new TextBox();
            Box.BorderStyle = BorderStyle.None;
            Box.BackColor = Theme.Field;
            Box.ForeColor = Theme.Text;
            Box.Font = Theme.Body;
            Box.GotFocus += delegate { focus = true; Invalidate(); };
            Box.LostFocus += delegate { focus = false; Invalidate(); };
            Controls.Add(Box);
        }
        public override string Text { get { return Box.Text; } set { Box.Text = value; } }
        public bool ReadOnly { get { return Box.ReadOnly; } set { Box.ReadOnly = value; Box.BackColor = Theme.Field; Box.ForeColor = Theme.Text; } }
        public int MaxLength { get { return Box.MaxLength; } set { Box.MaxLength = value; } }
        // several lines (Enter starts a new one), with a scroll bar in the colours of the theme
        public bool Multiline
        {
            get { return Box.Multiline; }
            set
            {
                Box.Multiline = value; Box.AcceptsReturn = value; Box.WordWrap = false;
                Box.ScrollBars = value ? ScrollBars.Both : ScrollBars.None;
                if (value) Glass.DarkScroll(Box);
                PerformLayout();
            }
        }

        protected override void OnLayout(LayoutEventArgs e)
        {
            if (Box.Multiline) Box.SetBounds(Theme.Px(10), Theme.Px(7), Math.Max(10, Width - Theme.Px(18)), Math.Max(10, Height - Theme.Px(14)));
            else
            {
                int h = Box.PreferredHeight;
                Box.SetBounds(Theme.Px(12), (Height - h) / 2, Math.Max(10, Width - Theme.Px(24)), h);
            }
            base.OnLayout(e);
        }
        protected override void OnEnabledChanged(EventArgs e)
        {
            Box.Enabled = Enabled;
            Box.BackColor = Enabled ? Theme.Field : Theme.FieldOff;
            Invalidate(); base.OnEnabledChanged(e);
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (GraphicsPath p = Theme.Round(r, Theme.Px(8)))
            {
                using (SolidBrush b = new SolidBrush(Enabled ? Theme.Field : Theme.FieldOff)) e.Graphics.FillPath(b, p);
                using (Pen pen = new Pen(focus ? Theme.AccentHi : Theme.FieldLine, focus ? 1.6f : 1f)) e.Graphics.DrawPath(pen, p);
            }
        }
    }

    // pill shaped "one of a few" choice
    public class Segmented : Control
    {
        private string[] opts = new string[0];
        private int sel;
        public event EventHandler Changed;

        public Segmented()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor | ControlStyles.Selectable, true);
            BackColor = Color.Transparent;
            Font = Theme.Body;
            Cursor = Cursors.Hand;
            TabStop = true;
        }

        public void SetOptions(string[] options) { opts = options ?? new string[0]; if (sel >= opts.Length) sel = 0; Invalidate(); }
        public int SelectedIndex { get { return sel; } set { sel = Math.Max(0, Math.Min(value, Math.Max(0, opts.Length - 1))); Invalidate(); } }

        private void Pick(int i)
        {
            if (i == sel) return;
            sel = i; Invalidate();
            if (Changed != null) Changed(this, EventArgs.Empty);
        }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            if (!Enabled || opts.Length == 0) return;
            int i = e.X * opts.Length / Math.Max(1, Width);
            Focus();
            if (i >= 0 && i < opts.Length) Pick(i);
            base.OnMouseDown(e);
        }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Right && sel < opts.Length - 1) { Pick(sel + 1); e.Handled = true; }
            if (e.KeyCode == Keys.Left && sel > 0) { Pick(sel - 1); e.Handled = true; }
            base.OnKeyDown(e);
        }
        protected override bool IsInputKey(Keys k) { return k == Keys.Left || k == Keys.Right || base.IsInputKey(k); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (GraphicsPath p = Theme.Round(r, r.Height / 2))
            {
                using (SolidBrush b = new SolidBrush(Theme.Field)) g.FillPath(b, p);
                using (Pen pen = new Pen(Focused ? Theme.Accent2 : Theme.FieldLine)) g.DrawPath(pen, p);
            }
            if (opts.Length == 0) return;
            int w = Width / opts.Length;
            for (int i = 0; i < opts.Length; i++)
            {
                Rectangle cell = new Rectangle(i * w + Theme.Px(3), Theme.Px(3), w - Theme.Px(6), Height - Theme.Px(7));
                if (i == sel)
                {
                    using (GraphicsPath p = Theme.Round(cell, cell.Height / 2))
                    {
                        if (Enabled)
                        {
                            using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(cell.X, cell.Y, Math.Max(2, cell.Width), Math.Max(2, cell.Height)), Theme.Accent, Theme.AccentHi, 0f))
                                g.FillPath(b, p);
                        }
                        else using (SolidBrush b = new SolidBrush(Theme.SegOff)) g.FillPath(b, p);
                    }
                }
                Color fore = !Enabled ? (i == sel ? Theme.SegOffText : Theme.Disabled) : (i == sel ? Color.White : Theme.Dim);
                TextRenderer.DrawText(g, opts[i], Font, cell, fore, Theme.Center);
            }
        }
    }

    // a drop-down list that looks like a field; the list opens as a dark menu
    public class DropField : Control
    {
        private List<string> items = new List<string>();
        private int sel = -1;
        private bool hot, focus;
        public string Placeholder = "";
        public event EventHandler Changed;

        public DropField()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor | ControlStyles.Selectable, true);
            BackColor = Color.Transparent;
            Font = Theme.Body;
            Cursor = Cursors.Hand;
            TabStop = true;
        }

        public int Count { get { return items.Count; } }
        public int SelectedIndex { get { return sel; } set { sel = (value >= 0 && value < items.Count) ? value : -1; Invalidate(); } }
        public string SelectedText { get { return (sel >= 0 && sel < items.Count) ? items[sel] : ""; } }

        public void SetItems(string[] arr, int select)
        {
            items = new List<string>(arr ?? new string[0]);
            sel = items.Count == 0 ? -1 : Math.Max(0, Math.Min(select, items.Count - 1));
            Invalidate();
        }

        private void Pick(int i)
        {
            if (i == sel) return;
            sel = i; Invalidate();
            if (Changed != null) Changed(this, EventArgs.Empty);
        }

        private void ShowMenu()
        {
            if (items.Count == 0) return;
            ContextMenuStrip m = DarkColors.NewMenu();
            m.Font = Font;
            for (int i = 0; i < items.Count; i++)
            {
                ToolStripMenuItem it = new ToolStripMenuItem(items[i]);
                it.ForeColor = Theme.Text;
                it.Checked = i == sel;
                int idx = i;
                it.Click += delegate { Pick(idx); };
                m.Items.Add(it);
            }
            m.MinimumSize = new Size(Width, 0);
            m.Closed += delegate { try { BeginInvoke(new MethodInvoker(m.Dispose)); } catch { } };
            m.Show(this, new Point(0, Height + Theme.Px(2)));
        }

        protected override void OnMouseDown(MouseEventArgs e) { if (Enabled && e.Button == MouseButtons.Left) { Focus(); ShowMenu(); } base.OnMouseDown(e); }
        protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { focus = true; Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { focus = false; Invalidate(); base.OnLostFocus(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override bool IsInputKey(Keys k) { return k == Keys.Up || k == Keys.Down || base.IsInputKey(k); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Down && sel < items.Count - 1) { Pick(sel + 1); e.Handled = true; }
            else if (e.KeyCode == Keys.Up && sel > 0) { Pick(sel - 1); e.Handled = true; }
            else if (e.KeyCode == Keys.Space || e.KeyCode == Keys.F4 || e.KeyCode == Keys.Enter) { ShowMenu(); e.Handled = true; }
            base.OnKeyDown(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (GraphicsPath p = Theme.Round(r, Theme.Px(8)))
            {
                Color fill = !Enabled ? Theme.FieldOff : (hot ? Theme.FieldHot : Theme.Field);
                using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p);
                using (Pen pen = new Pen(focus ? Theme.AccentHi : Theme.FieldLine, focus ? 1.6f : 1f)) g.DrawPath(pen, p);
            }
            string txt = sel >= 0 ? items[sel] : Placeholder;
            Color fore = !Enabled ? Theme.Disabled : (sel >= 0 ? Theme.Text : Theme.Dim);
            TextRenderer.DrawText(g, txt, Font, new Rectangle(Theme.Px(12), 0, Width - Theme.Px(40), Height), fore, Theme.LeftLine);
            TextRenderer.DrawText(g, "\uE70D", Theme.IconSmall, new Rectangle(Width - Theme.Px(30), 0, Theme.Px(22), Height), Enabled ? Theme.Dim : Theme.Disabled, Theme.Center);
        }
    }

    // on/off switch with a caption
    public class Toggle : Control
    {
        private bool on, hot;
        public event EventHandler CheckedChanged;

        public Toggle()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor | ControlStyles.Selectable, true);
            BackColor = Color.Transparent;
            Font = Theme.Body;
            Cursor = Cursors.Hand;
            TabStop = true;
        }

        public bool Checked
        {
            get { return on; }
            set { if (on == value) return; on = value; Invalidate(); if (CheckedChanged != null) CheckedChanged(this, EventArgs.Empty); }
        }

        protected override void OnClick(EventArgs e) { if (Enabled) { Focus(); Checked = !Checked; } base.OnClick(e); }
        protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Space && Enabled) { Checked = !Checked; e.Handled = true; } base.OnKeyDown(e); }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
        protected override void OnMouseEnter(EventArgs e) { hot = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            int tw = Theme.Px(34), th = Theme.Px(18);
            Rectangle track = new Rectangle(0, (Height - th) / 2, tw, th);
            using (GraphicsPath p = Theme.Round(track, th / 2))
            {
                if (on && Enabled)
                {
                    using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(track.X, track.Y, Math.Max(2, track.Width), Math.Max(2, track.Height)), Theme.Accent, Theme.AccentHi, 0f))
                        g.FillPath(b, p);
                }
                else using (SolidBrush b = new SolidBrush(on ? Theme.ToggleOff : Theme.Field)) g.FillPath(b, p);
                using (Pen pen = new Pen(Focused ? Theme.Accent2 : (on ? Theme.AccentHi : (hot ? Theme.AccentHi : Theme.FieldLine)))) g.DrawPath(pen, p);
            }
            int k = th - Theme.Px(6);
            int kx = on ? track.Right - k - Theme.Px(3) : track.X + Theme.Px(3);
            using (SolidBrush b = new SolidBrush(!Enabled ? Theme.Disabled : (on ? Color.White : Theme.Dim)))
                g.FillEllipse(b, kx, track.Y + Theme.Px(3), k, k);
            TextRenderer.DrawText(g, Text, Font, new Rectangle(tw + Theme.Px(10), 0, Width - tw - Theme.Px(10), Height),
                Enabled ? Theme.Text : Theme.Disabled, Theme.LeftLine);
        }
    }

    // progress bar: gradient fill, indeterminate (marquee) mode, error colour
    public class GlowBar : Control
    {
        private double val;
        private bool marquee, error;
        private int offset;
        private Timer timer;

        public GlowBar()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
            timer = new Timer();
            timer.Interval = 30;
            timer.Tick += delegate { offset += Math.Max(2, Width / 90); Invalidate(); };
        }

        public double Value { get { return val; } set { val = Math.Max(0, Math.Min(100, value)); Invalidate(); } }
        public bool Error { get { return error; } set { error = value; Invalidate(); } }
        public bool Marquee
        {
            get { return marquee; }
            set { if (marquee == value) return; marquee = value; if (value) timer.Start(); else timer.Stop(); Invalidate(); }
        }

        protected override void Dispose(bool disposing) { if (disposing && timer != null) { timer.Stop(); timer.Dispose(); timer = null; } base.Dispose(disposing); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (GraphicsPath p = Theme.Round(r, r.Height / 2))
                using (SolidBrush b = new SolidBrush(Theme.Field)) g.FillPath(b, p);
            Color c1 = error ? Theme.Danger : Theme.Accent, c2 = error ? Color.FromArgb(251, 146, 60) : Theme.Accent2;
            Rectangle f;
            if (marquee)
            {
                int w = Math.Max(r.Height, Width / 4);
                int x = (offset % (Width + w)) - w;
                f = new Rectangle(x, 0, w, r.Height);
            }
            else
            {
                int w = (int)((Width - 1) * val / 100.0);
                if (w > 0 && w < r.Height) w = r.Height;
                if (w <= 0) return;
                f = new Rectangle(0, 0, w, r.Height);
            }
            g.SetClip(r);
            using (GraphicsPath p = Theme.Round(f, f.Height / 2))
            using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(0, 0, Math.Max(2, Width), Math.Max(2, Height)), c1, c2, 0f))
                g.FillPath(b, p);
            g.ResetClip();
        }
    }

    // round badge with a symbol for the message dialog
    public class Badge : Control
    {
        public int Kind;
        public Badge()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Color c = Kind == 2 ? Theme.Danger : (Kind == 1 ? Theme.Warn : (Kind == 3 ? Theme.AccentHi : Theme.Accent2));
            string glyph = Kind == 2 ? "\uE711" : (Kind == 1 ? "\uE7BA" : (Kind == 3 ? "\uE9CE" : "\uE946"));
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (SolidBrush b = new SolidBrush(Color.FromArgb(48, c))) g.FillEllipse(b, r);
            using (Pen p = new Pen(c, 1.5f)) g.DrawEllipse(p, r);
            TextRenderer.DrawText(g, glyph, Theme.Icon, r, c, Theme.Center);
        }
    }

    public static class Dialogs
    {
        // returns the index of the clicked button, or cancelIndex for Esc / the close box
        public static int Msg(IWin32Window owner, string title, string text, string[] buttons, int primary, int kind, int cancelIndex)
        {
            AppForm d = new AppForm();
            d.Header = false;
            d.Text = title;
            d.ShowInTaskbar = owner == null;
            d.MinimizeBox = false;
            d.StartPosition = owner == null ? FormStartPosition.CenterScreen : FormStartPosition.CenterParent;
            int W = 500;
            Size sz = TextRenderer.MeasureText(text, Theme.Body, new Size(Theme.Px(W - 104), 4000), TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
            int th = Math.Max(Theme.Px(44), sz.Height + Theme.Px(6));
            Badge bd = new Badge(); bd.Kind = kind;
            bd.SetBounds(Theme.Px(24), Theme.Px(24), Theme.Px(40), Theme.Px(40));
            d.Controls.Add(bd);
            Label l = new Label();
            l.UseMnemonic = false;
            l.BackColor = Color.Transparent; l.ForeColor = Theme.Text; l.Font = Theme.Body;
            l.Text = text;
            l.SetBounds(Theme.Px(80), Theme.Px(24), Theme.Px(W - 104), th);
            d.Controls.Add(l);
            int by = Theme.Px(24) + Math.Max(th, Theme.Px(40)) + Theme.Px(24);
            int result = cancelIndex;
            int bw = Theme.Px(128), gap = Theme.Px(8);
            int x = Theme.Px(W - 24);
            FlatButton first = null;
            for (int i = buttons.Length - 1; i >= 0; i--)
            {
                FlatButton b = new FlatButton();
                b.Text = buttons[i];
                b.Primary = i == primary;
                x -= bw;
                b.SetBounds(x, by, bw, Theme.Px(38));
                x -= gap;
                int idx = i;
                b.Click += delegate { result = idx; d.Close(); };
                d.Controls.Add(b);
                if (i == primary) first = b;
            }
            d.ClientSize = new Size(Theme.Px(W), by + Theme.Px(38) + Theme.Px(20));
            d.KeyDown += delegate(object s, KeyEventArgs e)
            {
                if (e.KeyCode == Keys.Escape) { result = cancelIndex; d.Close(); }
            };
            d.Shown += delegate { if (first != null) first.Focus(); };
            d.ShowDialog(owner);
            d.Dispose();
            return result;
        }
    }

    public class FileDropEventArgs : EventArgs
    {
        public string[] Files;
        public Form Form;
        public FileDropEventArgs(string[] files, Form form) { Files = files; Form = form; }
    }

    // the Explorer style folder dialog of Windows Vista and later (IFileOpenDialog with FOS_PICKFOLDERS):
    // address bar, search, Quick access and a path that can be pasted, instead of the old tree of FolderBrowserDialog.
    // Returns the folder, null when cancelled; throws when the dialog cannot be made (the caller then uses the old one).
    public static class FolderPicker
    {
        [ComImport, Guid("DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7")]
        class FileOpenDialogCo { }

        [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IFileDialog
        {
            [PreserveSig] int Show(IntPtr parent);
            void SetFileTypes(uint cFileTypes, IntPtr rgFilterSpec);
            void SetFileTypeIndex(uint iFileType);
            void GetFileTypeIndex(out uint piFileType);
            void Advise(IntPtr pfde, out uint pdwCookie);
            void Unadvise(uint dwCookie);
            void SetOptions(uint fos);
            void GetOptions(out uint pfos);
            void SetDefaultFolder(IShellItem psi);
            void SetFolder(IShellItem psi);
            void GetFolder(out IShellItem ppsi);
            void GetCurrentSelection(out IShellItem ppsi);
            void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string pszName);
            void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string pszName);
            void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string pszTitle);
            void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string pszText);
            void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string pszLabel);
            void GetResult(out IShellItem ppsi);
            void AddPlace(IShellItem psi, int fdap);
            void SetDefaultExtension([MarshalAs(UnmanagedType.LPWStr)] string pszDefaultExtension);
            void Close(int hr);
            void SetClientGuid(ref Guid guid);
            void ClearClientData();
            void SetFilter(IntPtr pFilter);
        }

        [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellItem
        {
            void BindToHandler(IntPtr pbc, ref Guid bhid, ref Guid riid, out IntPtr ppv);
            void GetParent(out IShellItem ppsi);
            void GetDisplayName(uint sigdnName, [MarshalAs(UnmanagedType.LPWStr)] out string ppszName);
            void GetAttributes(uint sfgaoMask, out uint psfgaoAttribs);
            void Compare(IShellItem psi, uint hint, out int piOrder);
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
        static extern void SHCreateItemFromParsingName(string pszPath, IntPtr pbc, ref Guid riid, out IShellItem ppv);

        const uint FOS_NOCHANGEDIR = 0x8, FOS_PICKFOLDERS = 0x20, FOS_FORCEFILESYSTEM = 0x40, FOS_PATHMUSTEXIST = 0x800;
        const uint SIGDN_FILESYSPATH = 0x80058000;
        const int ERROR_CANCELLED = unchecked((int)0x800704C7);

        public static string Show(IWin32Window owner, string title, string initialFolder)
        {
            IFileDialog d = (IFileDialog)new FileOpenDialogCo();
            try
            {
                uint o; d.GetOptions(out o);
                d.SetOptions(o | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_NOCHANGEDIR);
                if (!string.IsNullOrEmpty(title)) d.SetTitle(title);
                if (!string.IsNullOrEmpty(initialFolder) && Directory.Exists(initialFolder))
                {
                    try
                    {
                        Guid g = typeof(IShellItem).GUID; IShellItem it;
                        SHCreateItemFromParsingName(initialFolder, IntPtr.Zero, ref g, out it);
                        d.SetFolder(it);
                    }
                    catch { }
                }
                int hr = d.Show(owner == null ? IntPtr.Zero : owner.Handle);
                if (hr == ERROR_CANCELLED) return null;
                if (hr != 0) Marshal.ThrowExceptionForHR(hr);
                IShellItem r; d.GetResult(out r);
                string path; r.GetDisplayName(SIGDN_FILESYSPATH, out path);
                return path;
            }
            finally { Marshal.ReleaseComObject(d); }
        }
    }

    // files and folders dropped from Explorer. The program runs as administrator: the OLE drag and drop of an Explorer
    // window that is not elevated never reaches it (UIPI), but WM_DROPFILES does once the window lets it in.
    // The message is posted, so one message filter of the thread sees it for every window (dialogs too).
    public static class FileDrop
    {
        [DllImport("shell32.dll")] private static extern void DragAcceptFiles(IntPtr h, bool accept);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern uint DragQueryFile(IntPtr drop, uint i, System.Text.StringBuilder buf, uint len);
        [DllImport("shell32.dll")] private static extern void DragFinish(IntPtr drop);
        [DllImport("user32.dll")] private static extern bool ChangeWindowMessageFilterEx(IntPtr h, uint msg, uint action, IntPtr info);
        private const int WM_DROPFILES = 0x0233, WM_COPYDATA = 0x004A, WM_COPYGLOBALDATA = 0x0049;

        public static event EventHandler<FileDropEventArgs> Dropped;

        private class Filter : IMessageFilter
        {
            public bool PreFilterMessage(ref Message m)
            {
                if (m.Msg != WM_DROPFILES) return false;
                Take(m.HWnd, m.WParam);
                return true;
            }
        }
        private static Filter filter;

        // the window and every control on it accept dropped files (call again after new controls got their window)
        public static void Enable(Control c)
        {
            if (filter == null) { filter = new Filter(); Application.AddMessageFilter(filter); }
            Accept(c);
        }
        private static void Accept(Control c)
        {
            if (c.IsHandleCreated)
            {
                try
                {
                    ChangeWindowMessageFilterEx(c.Handle, WM_DROPFILES, 1, IntPtr.Zero);
                    ChangeWindowMessageFilterEx(c.Handle, WM_COPYDATA, 1, IntPtr.Zero);
                    ChangeWindowMessageFilterEx(c.Handle, WM_COPYGLOBALDATA, 1, IntPtr.Zero);
                    DragAcceptFiles(c.Handle, true);
                }
                catch { }
            }
            foreach (Control k in c.Controls) Accept(k);
        }

        private static void Take(IntPtr hwnd, IntPtr drop)
        {
            List<string> list = new List<string>();
            try
            {
                uint n = DragQueryFile(drop, 0xFFFFFFFF, null, 0);
                for (uint i = 0; i < n; i++)
                {
                    uint len = DragQueryFile(drop, i, null, 0);
                    System.Text.StringBuilder sb = new System.Text.StringBuilder((int)len + 1);
                    DragQueryFile(drop, i, sb, len + 1);
                    if (sb.Length > 0) list.Add(sb.ToString());
                }
            }
            finally { DragFinish(drop); }
            Control c = Control.FromHandle(hwnd);
            Form f = c as Form;
            if (f == null && c != null) f = c.FindForm();
            if (list.Count > 0 && Dropped != null) Dropped(f, new FileDropEventArgs(list.ToArray(), f));
        }
    }

    // raw access to a physical disk (used to write the UEFI:NTFS partition image)
    public static class RawDisk
    {
        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        private static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr sa, uint disposition, uint flags, IntPtr template);

        private static FileStream Open(int disk, bool write)
        {
            SafeFileHandle h = CreateFile(@"\\.\PhysicalDrive" + disk, write ? 0xC0000000 : 0x80000000, 3, IntPtr.Zero, 3, write ? 0x80000000 : 0, IntPtr.Zero);
            if (h.IsInvalid) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            return new FileStream(h, write ? FileAccess.ReadWrite : FileAccess.Read, 4096, false);
        }

        public static void Write(int disk, long offset, byte[] data)
        {
            using (FileStream fs = Open(disk, true))
            {
                fs.Seek(offset, SeekOrigin.Begin);
                fs.Write(data, 0, data.Length);
                fs.Flush();
            }
        }

        public static byte[] Read(int disk, long offset, int length)
        {
            byte[] b = new byte[length];
            using (FileStream fs = Open(disk, false))
            {
                fs.Seek(offset, SeekOrigin.Begin);
                int got = 0;
                while (got < length) { int n = fs.Read(b, got, length - got); if (n <= 0) break; got += n; }
            }
            return b;
        }
    }

    // one El Torito boot image of an ISO: Platform 0 = BIOS, 0xEF = UEFI; Media 0 = no emulation, 1-3 floppy, 4 hard disk
    public class BootImage
    {
        public int Platform;
        public int Media;
        public byte[] Data;
    }

    // ISO helpers: reading the boot images of an ISO, and file streams for IMAPI2 (Windows' own ISO writer)
    public static class Iso
    {
        [DllImport("shlwapi.dll", CharSet = CharSet.Unicode, ExactSpelling = true, PreserveSig = false)]
        private static extern void SHCreateStreamOnFileEx(string file, uint mode, uint attributes, bool create, IntPtr template, out System.Runtime.InteropServices.ComTypes.IStream stream);

        // read-only IStream of a file (STGM_READ | STGM_SHARE_DENY_NONE)
        public static object OpenStream(string path)
        {
            System.Runtime.InteropServices.ComTypes.IStream s;
            SHCreateStreamOnFileEx(path, 0x40, 0, false, IntPtr.Zero, out s);
            return s;
        }

        // IMAPI2 BootImageOptionsArray (BIOS + UEFI): PowerShell can not pass the array of COM objects itself
        public static void SetBootOptions(object image, object[] options)
        {
            object[] v = new object[options.Length];
            for (int i = 0; i < v.Length; i++)
            {
                object o = options[i];
                // PowerShell may hand over its wrapper (PSObject) instead of the COM object
                System.Reflection.PropertyInfo bp = o == null ? null : o.GetType().GetProperty("BaseObject");
                if (bp != null && !Marshal.IsComObject(o)) o = bp.GetValue(o, null);
                v[i] = o;
            }
            image.GetType().InvokeMember("BootImageOptionsArray", System.Reflection.BindingFlags.SetProperty, null, image, new object[] { v });
        }

        // copies one block of an IStream to a .NET stream; returns the bytes copied (0 at the end)
        public static int Pump(object stream, Stream output, byte[] buffer)
        {
            System.Runtime.InteropServices.ComTypes.IStream s = (System.Runtime.InteropServices.ComTypes.IStream)stream;
            IntPtr pcb = Marshal.AllocHGlobal(4);
            try
            {
                Marshal.WriteInt32(pcb, 0);
                s.Read(buffer, buffer.Length, pcb);
                int n = Marshal.ReadInt32(pcb);
                if (n > 0) output.Write(buffer, 0, n);
                return n;
            }
            finally { Marshal.FreeHGlobal(pcb); }
        }

        private static byte[] ReadAt(FileStream f, long offset, int length)
        {
            byte[] b = new byte[length];
            f.Seek(offset, SeekOrigin.Begin);
            int got = 0;
            while (got < length) { int n = f.Read(b, got, length - got); if (n <= 0) break; got += n; }
            if (got < length) throw new EndOfStreamException();
            return b;
        }

        // size of a FAT volume from its boot sector (0: not a FAT boot sector)
        private static long FatSize(byte[] b)
        {
            if (b.Length < 512 || b[510] != 0x55 || b[511] != 0xAA) return 0;
            int bps = BitConverter.ToUInt16(b, 11);
            if (bps != 512 && bps != 1024 && bps != 2048 && bps != 4096) return 0;
            long ts = BitConverter.ToUInt16(b, 19);
            if (ts == 0) ts = BitConverter.ToUInt32(b, 32);
            return ts * bps;
        }

        // size of a hard disk image from its partition table (0: none)
        private static long MbrSize(byte[] b)
        {
            if (b.Length < 512 || b[510] != 0x55 || b[511] != 0xAA) return 0;
            long end = 0;
            for (int i = 0; i < 4; i++)
            {
                int o = 446 + i * 16;
                long e = ((long)BitConverter.ToUInt32(b, o + 8) + BitConverter.ToUInt32(b, o + 12)) * 512;
                if (e > end) end = e;
            }
            return end;
        }

        private static void AddEntry(FileStream f, List<BootImage> list, byte[] c, int o, int platform)
        {
            if (c[o] != 0x88) return;                       // not bootable
            if (platform != 0 && platform != 0xEF) return;  // only x86 BIOS and UEFI
            foreach (BootImage x in list) if (x.Platform == platform) return;
            int media = c[o + 1] & 0x0F;
            long count = BitConverter.ToUInt16(c, o + 6);
            long lba = BitConverter.ToUInt32(c, o + 8);
            long size;
            switch (media)
            {
                case 1: size = 1228800; break;
                case 2: size = 1474560; break;
                case 3: size = 2949120; break;
                default: size = count * 512; break;
            }
            // the sector count of UEFI and hard disk images is often wrong (1, or 0): the image itself says how big it is
            if (platform == 0xEF || media == 4)
            {
                byte[] bs = ReadAt(f, lba * 2048, 512);
                long real = media == 4 ? MbrSize(bs) : FatSize(bs);
                if (real > size) size = real;
            }
            if (size <= 0 || size > 64L * 1024 * 1024 || lba * 2048 + size > f.Length) return;
            list.Add(new BootImage { Platform = platform, Media = media, Data = ReadAt(f, lba * 2048, (int)size) });
        }

        // the El Torito boot images of an ISO file (empty when it has none)
        public static BootImage[] ReadBootImages(string iso)
        {
            List<BootImage> list = new List<BootImage>();
            using (FileStream f = new FileStream(iso, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            {
                if (f.Length < 18 * 2048) return list.ToArray();
                byte[] vd = ReadAt(f, 17L * 2048, 2048);
                if (vd[0] != 0 || System.Text.Encoding.ASCII.GetString(vd, 1, 5) != "CD001" ||
                    !System.Text.Encoding.ASCII.GetString(vd, 7, 23).StartsWith("EL TORITO SPECIFICATION")) return list.ToArray();
                long cat = BitConverter.ToUInt32(vd, 0x47);
                if (cat * 2048 + 2048 > f.Length) return list.ToArray();
                byte[] c = ReadAt(f, cat * 2048, 2048);
                if (c[0] != 1 || c[0x1E] != 0x55 || c[0x1F] != 0xAA) return list.ToArray();
                AddEntry(f, list, c, 32, c[1]);
                int p = 64;
                while (p + 32 <= c.Length)
                {
                    byte h = c[p];
                    if (h != 0x90 && h != 0x91) break;
                    int platform = c[p + 1];
                    int n = BitConverter.ToUInt16(c, p + 2);
                    p += 32;
                    for (int i = 0; i < n && p + 32 <= c.Length; p += 32)
                    {
                        if (c[p] == 0x44) continue;             // extension entry of the one before
                        AddEntry(f, list, c, p, platform);
                        i++;
                    }
                    if (h == 0x91) break;
                }
            }
            return list.ToArray();
        }
    }
}
