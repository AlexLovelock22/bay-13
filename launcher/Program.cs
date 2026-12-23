using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Bay 13 Launcher")]
[assembly: AssemblyProduct("Bay 13")]
[assembly: AssemblyVersion("1.0.0.0")]

/// Installs Bay 13, keeps it up to date and starts it. For testing it can be told where to put the game, where to look for it, and
/// to get on with it without a window:
///   Bay13-Launcher.exe [--to=folder] [--from=address of game.json] [--quiet] [--repair]
static class Program {
	[STAThread]
	static int Main(string[] said) {
		Func<string, string, string> option = (name, otherwise) => {
			var found = said.FirstOrDefault(word => word.StartsWith("--" + name + "="));
			return found == null ? otherwise : found.Substring(name.Length + 3);
		};
		var folder = option("to", Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Bay13"));
		var updater = new Updater(Path.GetFullPath(folder), option("from", Updater.LATEST));
		var me = Assembly.GetExecutingAssembly().Location;
		bool first;
		using (var only = new Mutex(true, "Bay13-Launcher-" + updater.Folder.ToLowerInvariant().Replace('\\', '/'), out first)) {
			if (!first && said.Contains("--renewed")) first = only.WaitOne(5000); // the one this replaces is still closing
			if (!first) {
				if (!said.Contains("--quiet")) MessageBox.Show("The Bay 13 launcher is open already.", "Bay 13");
				return 2;
			}
			try { File.Delete(me + ".old"); } catch (Exception) {} // still closing: next time, then
			var renew = !said.Contains("--renewed");
			if (said.Contains("--quiet")) return Quietly(updater, said.Contains("--repair"), renew ? me : null);
			Application.EnableVisualStyles();
			Application.SetCompatibleTextRenderingDefault(false);
			var window = new Window(updater, renew ? me : null);
			Application.Run(window);
			if (window.Renewed)
				Process.Start(me, string.Join(" ", said.Concat(new[] { "--renewed" }).Select(word => "\"" + word.TrimEnd('\\') + "\"").ToArray()));
		}
		return 0;
	}

	/// What it did goes in launcher.log, in the game's folder.
	static int Quietly(Updater updater, bool repair, string me) {
		var says = "";
		var worked = false;
		try {
			updater.Ask();
			if (me != null && updater.Renew(me)) says = "renewed";
			else {
				updater.Compare(repair);
				says = updater.Version + ": " + updater.Needed.Count + " files, " + Updater.Size(updater.ToFetch);
				if (updater.Needed.Count > 0) updater.Update();
			}
			worked = true;
		} catch (Exception why) {
			says += (says == "" ? "" : ". ") + (why is Trouble ? why.Message : why.ToString());
		}
		Directory.CreateDirectory(updater.Folder);
		File.WriteAllText(Path.Combine(updater.Folder, "launcher.log"), says + "\r\n");
		return worked ? 0 : 1;
	}
}
