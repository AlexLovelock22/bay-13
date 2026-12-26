using Bay13.Accounts;
using Npgsql;

// Bay 13's accounts: who players are, and what they have. README.md says how it fits in.
try {
	var settings = Settings.Read();
	var app = App.Build(settings);
	var store = app.Services.GetRequiredService<Store>();
	for (var tries = 1; ; tries++) { // the database may still be starting
		try { await store.Update(); break; }
		catch (NpgsqlException why) when (tries < 30 && why.IsTransient) {
			if (tries == 1) Console.WriteLine("Bay 13 accounts: waiting for the database");
			await Task.Delay(2000);
		}
	}
	Console.WriteLine($"Bay 13 accounts: ready at {settings.Address}{(settings.Pretend ? ", with test players" : "")}");
	await app.RunAsync();
	return 0;
} catch (Trouble why) {
	Console.Error.WriteLine("Bay 13 accounts: " + why.Message);
	return 1;
}
