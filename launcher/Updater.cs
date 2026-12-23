using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

/// Something went wrong that the player can be told about as it is.
class Trouble : Exception {
	public Trouble(string says) : base(says) {}
}

/// One file of the game, as game.json has it (tools/split.py).
class Piece {
	public string Name, Url, Sum;
	public long Size, Download; // bytes on the disk, and to fetch
}

/// Keeps the game in a folder the same as the newest release. Everything new is fetched and checked before anything old is
/// touched, so stopping halfway leaves a game that still works, and what had arrived isn't fetched again.
class Updater {
	public const int NUMBER = 1; // goes up when the launcher itself changes: older ones then replace themselves
	public const string LATEST = "https://github.com/AlexLovelock22/bay-13/releases/latest/download/game.json";
	const int TRIES = 4;

	public readonly string Folder;
	public string Version = "";
	public List<Piece> Needed = new List<Piece>();
	public long ToFetch, ToStore, Fetched;
	public string Doing = "";
	public volatile bool Stop;
	readonly string _from;
	readonly List<Piece> _pieces = new List<Piece>();
	readonly Dictionary<string, string> _known = new Dictionary<string, string>(); // files that were right when last looked at
	string _listing;
	Dictionary<string, object> _launcher;

	public Updater(string folder, string from) {
		Folder = folder;
		_from = from;
		ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072; // TLS 1.2: old versions of .NET don't ask for it
		ServicePointManager.DefaultConnectionLimit = 4;
	}

	public string Game { get { return At("Bay13.exe"); } }
	/// There's a whole game here, if perhaps an old one.
	public bool Installed { get { return File.Exists(At("game.json")) && File.Exists(Game) && File.Exists(At("Bay13.pck")); } }

	string At(string name) { return Path.Combine(Folder, name); }

	// --- What there is, and what's missing ---

	/// Asks what the newest release is.
	public void Ask() {
		Doing = "Looking for a new version";
		_listing = Try(delegate {
			using (var answer = Open(_from))
			using (var reader = new StreamReader(answer.GetResponseStream(), Encoding.UTF8))
				return reader.ReadToEnd();
		}, Installed ? 2 : TRIES); // there's something to play already, so don't keep them waiting
		Read(_listing);
	}

	void Read(string listing) {
		try {
			var all = (Dictionary<string, object>)new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.DeserializeObject(listing);
			_pieces.Clear();
			Version = (string)all["version"];
			foreach (Dictionary<string, object> file in (IEnumerable)all["files"]) {
				var piece = new Piece { Name = (string)file["name"], Url = (string)file["url"], Sum = (string)file["sha256"],
					Size = Convert.ToInt64(file["size"]), Download = Convert.ToInt64(file["download"]) };
				if (piece.Name != Path.GetFileName(piece.Name) || piece.Name.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0)
					throw new FormatException();
				_pieces.Add(piece);
			}
			_launcher = all.ContainsKey("launcher") ? (Dictionary<string, object>)all["launcher"] : null;
		} catch (Exception why) {
			if (why is KeyNotFoundException || why is InvalidCastException || why is ArgumentException || why is FormatException || why is InvalidOperationException)
				throw new Trouble("Couldn't make sense of what GitHub said. Try again later.");
			throw;
		}
	}

	/// Works out what has to be fetched. Reading 3 GB takes a while, so files that haven't been touched since they were last
	/// found to be right are taken to be, unless everything's to be looked at.
	public void Compare(bool everything) {
		Doing = "Checking the game's files";
		Remember();
		if (everything) _known.Clear();
		Needed = _pieces.Where(piece => !IsRight(piece, At(piece.Name))).ToList();
		ToFetch = Needed.Where(piece => !IsRight(piece, At(piece.Name + ".new"))).Sum(piece => piece.Download);
		ToStore = Needed.Where(piece => !File.Exists(At(piece.Name + ".new"))).Sum(piece => piece.Size);
		Fetched = 0;
		Note();
	}

	bool IsRight(Piece piece, string path) {
		var file = new FileInfo(path);
		if (!file.Exists || file.Length != piece.Size) return false;
		string sum;
		if (!_known.TryGetValue(Stamp(file), out sum)) {
			sum = Sum(path);
			_known[Stamp(file)] = sum;
		}
		return sum == piece.Sum;
	}

	static string Stamp(FileInfo file) { return file.Name + "|" + file.Length + "|" + file.LastWriteTimeUtc.Ticks; }

	void Remember() {
		_known.Clear();
		if (!File.Exists(At("checked.txt"))) return;
		foreach (var line in File.ReadAllLines(At("checked.txt"))) {
			var at = line.LastIndexOf('|');
			if (at > 0) _known[line.Substring(0, at)] = line.Substring(at + 1);
		}
	}

	void Note() {
		if (!Directory.Exists(Folder)) return;
		var here = new HashSet<string>(new DirectoryInfo(Folder).GetFiles().Select(file => Stamp(file)));
		File.WriteAllLines(At("checked.txt"), _known.Where(known => here.Contains(known.Key)).Select(known => known.Key + "|" + known.Value).ToArray());
	}

	string Sum(string path) {
		using (var sha = SHA256.Create())
		using (var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 1 << 20)) {
			var some = new byte[1 << 20];
			int got;
			while ((got = file.Read(some, 0, some.Length)) > 0) {
				if (Stop) throw new OperationCanceledException();
				sha.TransformBlock(some, 0, got, null, 0);
			}
			sha.TransformFinalBlock(some, 0, 0);
			return Hex(sha.Hash);
		}
	}

	static string Hex(byte[] sum) { return BitConverter.ToString(sum).Replace("-", "").ToLowerInvariant(); }

	// --- Fetching it ---

	public void Update() {
		Directory.CreateDirectory(Folder);
		var spare = new DriveInfo(Path.GetPathRoot(Path.GetFullPath(Folder))).AvailableFreeSpace;
		if (spare < ToStore + 200000000)
			throw new Trouble(string.Format("There isn't room: it needs {0} free, and there's {1}.", Size(ToStore + 200000000), Size(spare)));
		foreach (var piece in Needed) {
			if (IsRight(piece, At(piece.Name + ".new"))) continue;
			Doing = Installed ? "Updating" : "Downloading the game";
			Try(delegate { Fetch(piece.Url, At(piece.Name), piece.Size, piece.Sum, true); return ""; });
			Note();
		}
		Swap();
	}

	void Fetch(string url, string to, long size, string sum, bool squeezed) {
		var before = Fetched;
		var part = to + ".part";
		try {
			using (var answer = Open(url))
			using (var raw = new Counted(answer.GetResponseStream(), this))
			using (var data = squeezed ? new GZipStream(raw, CompressionMode.Decompress) : (Stream)raw)
			using (var sha = SHA256.Create())
			using (var file = new FileStream(part, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20)) {
				var some = new byte[1 << 17];
				int got;
				long all = 0;
				while ((got = data.Read(some, 0, some.Length)) > 0) {
					sha.TransformBlock(some, 0, got, null, 0);
					file.Write(some, 0, got);
					all += got;
					if (all > size) break;
				}
				sha.TransformFinalBlock(some, 0, 0);
				if (all != size || Hex(sha.Hash) != sum) throw new InvalidDataException();
			}
			File.Delete(to + ".new");
			File.Move(part, to + ".new");
			_known[Stamp(new FileInfo(to + ".new"))] = sum;
		} catch {
			Fetched = before;
			throw;
		}
	}

	/// The new files take the old ones' places, all together.
	void Swap() {
		Doing = "Finishing";
		foreach (var name in new[] { "Bay13.exe", "Bay13.pck" })
			if (File.Exists(At(name)))
				try {
					using (File.Open(At(name), FileMode.Open, FileAccess.ReadWrite, FileShare.None)) {}
				} catch (IOException) {
					throw new Trouble("Bay 13 is running. Close it, then try again.");
				}
		foreach (var piece in Needed.OrderBy(piece => piece.Name.StartsWith("Bay13"))) {
			File.Delete(At(piece.Name));
			File.Move(At(piece.Name + ".new"), At(piece.Name));
			_known[Stamp(new FileInfo(At(piece.Name)))] = piece.Sum;
		}
		File.WriteAllText(At("game.json"), _listing);
		// Only what this put here: old art, and downloads that were given up on
		var wanted = new HashSet<string>(_pieces.Select(piece => piece.Name), StringComparer.OrdinalIgnoreCase);
		foreach (var file in new DirectoryInfo(Folder).GetFiles("art-*.pck*").Concat(new DirectoryInfo(Folder).GetFiles("*.part")))
			if (!wanted.Contains(file.Name))
				try { file.Delete(); } catch (IOException) {}
		Needed.Clear();
		Note();
	}

	// --- The launcher itself ---

	/// Puts a newer launcher in this one's place, if there is one. It has to be started again if so.
	public bool Renew(string me) {
		if (_launcher == null || Convert.ToInt32(_launcher["number"]) <= NUMBER) return false;
		Doing = "Updating the launcher";
		try {
			Try(delegate { Fetch((string)_launcher["url"], me, Convert.ToInt64(_launcher["size"]), (string)_launcher["sha256"], false); return ""; });
			Fetched = 0;
			File.Delete(me + ".old");
			File.Move(me, me + ".old"); // it can be renamed while it's running, but not replaced
			try {
				File.Move(me + ".new", me);
			} catch {
				File.Move(me + ".old", me);
				throw;
			}
			return true;
		} catch (Exception why) {
			if (why is Trouble || why is IOException || why is UnauthorizedAccessException) return false; // the old one will do
			throw;
		}
	}

	// --- GitHub ---

	HttpWebResponse Open(string url) {
		if (!url.StartsWith("https://") && !_from.StartsWith("http://127.0.0.1")) throw new Trouble("That isn't a safe address to download from.");
		var ask = (HttpWebRequest)WebRequest.Create(url);
		ask.UserAgent = "Bay13-Launcher/" + NUMBER;
		ask.Timeout = 20000;
		ask.ReadWriteTimeout = 20000;
		ask.Headers[HttpRequestHeader.CacheControl] = "no-cache";
		return (HttpWebResponse)ask.GetResponse();
	}

	T Try<T>(Func<T> what, int tries = TRIES) {
		for (var go = 1; ; go++) {
			var says = "";
			try {
				return what();
			} catch (WebException why) {
				var answer = why.Response as HttpWebResponse;
				if (answer != null && answer.StatusCode == HttpStatusCode.NotFound)
					throw new Trouble("There isn't a release there to download. Try again later.");
				says = "Can't reach GitHub. Check you're online.";
			} catch (InvalidDataException) {
				says = "A download keeps arriving damaged. Try again later.";
			} catch (IOException why) {
				var code = why.HResult & 0xFFFF;
				if (code == 112 || code == 39) throw new Trouble("There's no room left on the disk.");
				if (code == 32) throw new Trouble("Another program is using the game's files. Close it, then try again.");
				says = "The connection keeps dropping. Try again to carry on from here.";
			}
			if (go == tries) throw new Trouble(says);
			for (var wait = 0; wait < go * 20; wait++) {
				if (Stop) throw new OperationCanceledException();
				Thread.Sleep(100);
			}
		}
	}

	public static string Size(long bytes) {
		return bytes >= 1000000000 ? (bytes / 1e9).ToString("0.0") + " GB" : bytes >= 10000000 ? (bytes / 1e6).ToString("0") + " MB" : (bytes / 1e6).ToString("0.0") + " MB";
	}

	/// Counts what comes through, and gives up when it's told to.
	class Counted : Stream {
		readonly Stream _under;
		readonly Updater _for;
		public Counted(Stream under, Updater to) { _under = under; _for = to; }
		public override int Read(byte[] into, int at, int most) {
			if (_for.Stop) throw new OperationCanceledException();
			var got = _under.Read(into, at, most);
			_for.Fetched += got;
			return got;
		}
		protected override void Dispose(bool all) { if (all) _under.Dispose(); base.Dispose(all); }
		public override bool CanRead { get { return true; } }
		public override bool CanSeek { get { return false; } }
		public override bool CanWrite { get { return false; } }
		public override long Length { get { throw new NotSupportedException(); } }
		public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
		public override void Flush() {}
		public override long Seek(long to, SeekOrigin from) { throw new NotSupportedException(); }
		public override void SetLength(long to) { throw new NotSupportedException(); }
		public override void Write(byte[] from, int at, int many) { throw new NotSupportedException(); }
	}
}
