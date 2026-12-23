using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

/// The launcher's window, in the game's own colours (build/ui.gd)
class Window : Form {
	const int WIDE = 960, HIGH = 540;
	static readonly Color FRAME = Color.FromArgb(22, 25, 29), EDGE = Color.FromArgb(69, 77, 84), RECESS = Color.FromArgb(8, 10, 13),
		ARMOUR = Color.FromArgb(212, 214, 209), DIM = Color.FromArgb(140, 148, 155), INK = Color.FromArgb(20, 23, 27),
		CYAN = Color.FromArgb(92, 224, 255), AMBER = Color.FromArgb(255, 168, 61), RED = Color.FromArgb(255, 110, 90);

	enum Now { Busy, Install, Ready, Failed }

	public bool Renewed;
	readonly Updater _updater;
	readonly string _me;
	readonly Image _back;
	readonly float _scale;
	readonly System.Windows.Forms.Timer _tick = new System.Windows.Forms.Timer { Interval = 33 };
	readonly Stopwatch _clock = Stopwatch.StartNew();
	Now _now = Now.Busy;
	string _says = "", _under = "";
	bool _bad, _moving;
	Thread _work;
	double _speed, _lastAt;
	long _last;
	string _over = "";
	Point _held;

	public Window(Updater updater, string me) {
		_updater = updater;
		_me = me;
		var here = Assembly.GetExecutingAssembly();
		_back = Image.FromStream(here.GetManifestResourceStream("back.jpg"));
		Icon = new Icon(here.GetManifestResourceStream("bay13.ico"));
		Text = "Bay 13";
		using (var screen = Graphics.FromHwnd(IntPtr.Zero)) _scale = screen.DpiX / 96f;
		AutoScaleMode = AutoScaleMode.None;
		FormBorderStyle = FormBorderStyle.None;
		StartPosition = FormStartPosition.CenterScreen;
		ClientSize = new Size(Px(WIDE), Px(HIGH));
		BackColor = FRAME;
		DoubleBuffered = true;
		_tick.Tick += delegate { Step(); };
		_tick.Start();
		Shown += delegate { Begin(false); };
		FormClosing += delegate { _updater.Stop = true; if (_work != null) _work.Join(3000); };
	}

	protected override CreateParams CreateParams {
		get { var made = base.CreateParams; made.ClassStyle |= 0x20000; made.Style |= 0x20000; return made; } // a shadow, and it minimises from the taskbar
	}

	int Px(float at) { return (int)Math.Round(at * _scale); }
	Rectangle Px(Rectangle at) { return new Rectangle(Px(at.X), Px(at.Y), Px(at.Width), Px(at.Height)); }

	// --- Working ---

	void Begin(bool repair) { Work(delegate {
		try {
			_updater.Ask();
		} catch (Trouble why) {
			if (!_updater.Installed) throw;
			Show(Now.Ready, "Ready to play", why.Message + " This may not be the newest version.", false);
			return;
		}
		if (_me != null && _updater.Renew(_me)) {
			BeginInvoke((Action)delegate { Renewed = true; Close(); });
			return;
		}
		_updater.Compare(repair);
		if (_updater.Needed.Count == 0) Show(Now.Ready, "Ready to play", "Version " + _updater.Version.TrimStart('v'), false);
		else if (!_updater.Installed)
			Show(Now.Install, "Ready to install", Updater.Size(_updater.ToFetch) + " to download, " + Updater.Size(_updater.ToStore) + " on your disk", false);
		else Get();
	}); }

	void Get() {
		_updater.Update();
		Show(Now.Ready, "Ready to play", "Version " + _updater.Version.TrimStart('v'), false);
	}

	void Work(Action what) {
		_now = Now.Busy;
		_says = _under = "";
		_bad = false;
		_speed = 0;
		_last = 0;
		_work = new Thread(delegate() {
			try {
				what();
			} catch (OperationCanceledException) {
			} catch (Trouble why) {
				Show(Now.Failed, "That didn't work", why.Message, true);
			} catch (Exception why) {
				Show(Now.Failed, "That didn't work", why.Message, true);
			}
		}) { IsBackground = true };
		_work.Start();
	}

	void Show(Now now, string says, string under, bool bad) {
		if (_updater.Stop) return;
		BeginInvoke((Action)delegate { _now = now; _says = says; _under = under; _bad = bad; Invalidate(); });
	}

	void Step() {
		if (_now != Now.Busy) return;
		var at = _clock.Elapsed.TotalSeconds;
		if (at - _lastAt >= 0.5) {
			var fresh = Math.Max(_updater.Fetched - _last, 0) / (at - _lastAt);
			_speed = _speed <= 0 ? fresh : _speed + (fresh - _speed) * 0.2;
			_last = _updater.Fetched;
			_lastAt = at;
		}
		Invalidate();
	}

	void Press() {
		if (_now == Now.Ready) Play();
		else if (_now == Now.Install) Work(Get);
		else if (_now == Now.Failed) Begin(false);
	}

	void Play() {
		try {
			Process.Start(new ProcessStartInfo(_updater.Game) { WorkingDirectory = _updater.Folder, UseShellExecute = false });
			Close();
		} catch (Exception why) {
			_now = Now.Failed;
			_says = "Bay 13 wouldn't start";
			_under = why.Message + ". Try Repair.";
			_bad = true;
			Invalidate();
		}
	}

	// --- The mouse and keyboard ---

	static readonly Rectangle GO = new Rectangle(668, 424, 262, 84), SHUT = new Rectangle(918, 0, 42, 34), DOWN = new Rectangle(876, 0, 42, 34),
		REPAIR = new Rectangle(20, 482, 62, 30), OPEN = new Rectangle(86, 482, 96, 30);

	string At(Point where) {
		if (Px(GO).Contains(where) && _now != Now.Busy) return "go";
		if (Px(SHUT).Contains(where)) return "shut";
		if (Px(DOWN).Contains(where)) return "down";
		if (Px(REPAIR).Contains(where) && _now != Now.Busy && _updater.Installed) return "repair";
		if (Px(OPEN).Contains(where) && Directory.Exists(_updater.Folder)) return "open";
		return "";
	}

	protected override void OnMouseMove(MouseEventArgs mouse) {
		if (_moving) { Location = new Point(Left + mouse.X - _held.X, Top + mouse.Y - _held.Y); return; }
		var over = At(mouse.Location);
		if (over == _over) return;
		_over = over;
		Cursor = over == "" ? Cursors.Default : Cursors.Hand;
		Invalidate();
	}

	protected override void OnMouseLeave(EventArgs _) { _over = ""; Invalidate(); }

	protected override void OnMouseDown(MouseEventArgs mouse) {
		_moving = mouse.Button == MouseButtons.Left && At(mouse.Location) == "";
		_held = mouse.Location;
	}

	protected override void OnMouseUp(MouseEventArgs mouse) {
		var was = _moving;
		_moving = false;
		if (was || mouse.Button != MouseButtons.Left || At(mouse.Location) != At(_held)) return;
		switch (At(mouse.Location)) {
			case "go": Press(); break;
			case "shut": Close(); break;
			case "down": WindowState = FormWindowState.Minimized; break;
			case "repair": Begin(true); break;
			case "open": Process.Start("explorer.exe", "\"" + _updater.Folder + "\""); break;
		}
	}

	protected override bool ProcessCmdKey(ref Message message, Keys key) {
		if (key == Keys.Enter) { Press(); return true; }
		if (key == Keys.Escape) { Close(); return true; }
		return base.ProcessCmdKey(ref message, key);
	}

	// --- Drawing ---

	Font Letters(float size, bool bold) { return new Font("Bahnschrift", size * _scale, bold ? FontStyle.Bold : FontStyle.Regular, GraphicsUnit.Pixel); }

	void Write(Graphics on, string what, float x, float y, float size, bool bold, Color colour, StringAlignment side = StringAlignment.Near, float wide = 0) {
		using (var font = Letters(size, bold))
		using (var ink = new SolidBrush(colour))
		using (var how = new StringFormat(StringFormat.GenericTypographic) { Alignment = side, Trimming = StringTrimming.EllipsisWord })
			if (wide > 0) on.DrawString(what, font, ink, new RectangleF(x * _scale, y * _scale, wide * _scale, size * 2.6f * _scale), how);
			else on.DrawString(what, font, ink, x * _scale, y * _scale, how);
	}

	PointF[] Slant(RectangleF at, float lean) {
		return new[] { new PointF((at.Left + lean) * _scale, at.Top * _scale), new PointF(at.Right * _scale, at.Top * _scale),
			new PointF((at.Right - lean) * _scale, at.Bottom * _scale), new PointF(at.Left * _scale, at.Bottom * _scale) };
	}

	protected override void OnPaint(PaintEventArgs paint) {
		var on = paint.Graphics;
		on.SmoothingMode = SmoothingMode.AntiAlias;
		on.TextRenderingHint = TextRenderingHint.AntiAlias;
		on.InterpolationMode = InterpolationMode.HighQualityBilinear;
		on.DrawImage(_back, new Rectangle(0, 0, ClientSize.Width, ClientSize.Height));
		using (var shade = new LinearGradientBrush(new Rectangle(0, 0, ClientSize.Width, Px(170)), Color.FromArgb(190, 8, 10, 13), Color.Transparent, 90f))
			on.FillRectangle(shade, 0, 0, ClientSize.Width, Px(169));
		Write(on, "BAY 13", 28, 26, 62, true, ARMOUR);

		foreach (var button in new[] { "down", "shut" }) {
			var at = Px(button == "shut" ? SHUT : DOWN);
			if (_over == button)
				using (var lit = new SolidBrush(button == "shut" ? Color.FromArgb(200, 190, 50, 40) : Color.FromArgb(70, 255, 255, 255))) on.FillRectangle(lit, at);
			using (var line = new Pen(ARMOUR, 1.6f * _scale)) {
				float x = at.X + at.Width / 2f, y = at.Y + at.Height / 2f, r = 5 * _scale;
				if (button == "down") on.DrawLine(line, x - r, y, x + r, y);
				else { on.DrawLine(line, x - r, y - r, x + r, y + r); on.DrawLine(line, x - r, y + r, x + r, y - r); }
			}
		}

		using (var panel = new SolidBrush(Color.FromArgb(238, FRAME))) on.FillRectangle(panel, 0, Px(388), ClientSize.Width, ClientSize.Height);
		using (var line = new Pen(EDGE, 2 * _scale)) on.DrawLine(line, 0, Px(388), ClientSize.Width, Px(388));
		var fetching = _now == Now.Busy && _updater.ToFetch > 0 && _updater.Fetched > 0;
		var part = fetching ? Math.Min((double)_updater.Fetched / _updater.ToFetch, 1) : 0;
		var says = _now == Now.Busy ? _updater.Doing : _says;
		var under = _under;
		if (fetching) {
			under = Updater.Size(_updater.Fetched) + " of " + Updater.Size(_updater.ToFetch);
			if (_speed > 1000) {
				var left = (_updater.ToFetch - _updater.Fetched) / _speed;
				under += "   " + Updater.Size((long)_speed) + "/s   " + (left < 90 ? Math.Ceiling(left) + " seconds" : Math.Ceiling(left / 60) + " minutes") + " left";
			}
		}
		Write(on, says, 28, 408, 23, true, _bad ? RED : _now == Now.Ready ? CYAN : ARMOUR);
		Write(on, under, 28, 438, 14, false, DIM, StringAlignment.Near, 600);
		if (_now == Now.Busy) {
			var bar = new RectangleF(28 * _scale, 464 * _scale, 606 * _scale, 6 * _scale);
			using (var back = new SolidBrush(RECESS)) on.FillRectangle(back, bar);
			var run = (float)(_clock.Elapsed.TotalSeconds * 0.6 % 1.3 - 0.3);
			var full = fetching ? new RectangleF(bar.X, bar.Y, (float)(bar.Width * part), bar.Height)
				: RectangleF.Intersect(bar, new RectangleF(bar.X + bar.Width * run, bar.Y, bar.Width * 0.3f, bar.Height));
			using (var fill = new SolidBrush(AMBER)) if (full.Width > 0) on.FillRectangle(fill, full);
		}

		Write(on, "Repair", REPAIR.X + 8, 490, 14, false, _over == "repair" ? CYAN : _now != Now.Busy && _updater.Installed ? ARMOUR : EDGE);
		Write(on, "Open folder", OPEN.X + 8, 490, 14, false, _over == "open" ? CYAN : Directory.Exists(_updater.Folder) ? ARMOUR : EDGE);

		var live = _now != Now.Busy;
		var warm = _over == "go";
		using (var frame = new SolidBrush(FRAME)) on.FillPolygon(frame, Slant(GO, 22));
		using (var rim = new Pen(EDGE, 2 * _scale)) on.DrawPolygon(rim, Slant(GO, 22));
		var inset = new RectangleF(GO.X + 9, GO.Y + 7, GO.Width - 18, GO.Height - 14);
		using (var face = new LinearGradientBrush(new RectangleF(0, inset.Top * _scale - 1, 10, inset.Height * _scale + 2),
				live ? warm ? Color.FromArgb(255, 219, 115) : Color.FromArgb(255, 199, 66) : Color.FromArgb(51, 59, 66),
				live ? warm ? Color.FromArgb(255, 163, 31) : Color.FromArgb(219, 133, 15) : Color.FromArgb(31, 36, 41), 90f))
			on.FillPolygon(face, Slant(inset, 18));
		var word = _now == Now.Install ? "INSTALL" : _now == Now.Failed ? "TRY AGAIN" : _now == Now.Ready ? "PLAY" : fetching ? (int)(part * 100) + "%" : "...";
		Write(on, word, GO.X + GO.Width / 2f, GO.Y + (word.Length > 7 ? 27 : 21), word.Length > 7 ? 32 : 42, true, live ? INK : DIM, StringAlignment.Center);
		using (var line = new Pen(EDGE, _scale)) on.DrawRectangle(line, 0, 0, ClientSize.Width - 1, ClientSize.Height - 1);
	}
}
