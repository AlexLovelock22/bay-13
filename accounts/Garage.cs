using System.Text.Json;
using System.Text.RegularExpressions;
using Npgsql;

namespace Bay13.Accounts;

public sealed record Robot(string Key, string Name, long Revision, JsonElement? Parts = null);
public sealed record Robots(long Revision, string[] Order, Robot[] All);
/// Base is the revision of it that whoever's changing it last saw, or 0 if they think it's new.
public sealed record Putting(string Name, JsonElement Parts, long Base);
public sealed record Ordering(string[] Order);

/// The robots somebody's saved. Each has a revision, so a computer that's behind can't write over what another one's done:
/// it's told, and sorts it out itself (build/account.gd in the game).
public sealed partial class Garage(Store store) {
	const int SLOTS = 40, NAME = 24; // RCGarage's
	const int ROWS = 1601, FAR = 10000; // RCGrid.MAX_BLOCKS and where it stands, and more than any number in one can be
	static readonly TimeSpan MISSED = TimeSpan.FromDays(30);

	[GeneratedRegex(@"\Arobot-[0-9a-z]{1,32}\z", RegexOptions.CultureInvariant)]
	private static partial Regex Key();

	public Task<Robots> List(long account) => store.Whole(async on => {
		var (revision, order) = await Hold(on, account);
		var all = new List<Robot>();
		await using var row = await Store.Say(on, "select key, named, revision from robots where account = $1 and deleted is null order by key", account).ExecuteReaderAsync();
		while (await row.ReadAsync()) all.Add(new Robot(row.GetString(0), row.GetString(1), row.GetInt64(2)));
		return new Robots(revision, order, [.. all]);
	});

	public Task<Robot?> Get(long account, string key) => store.Whole(async on => {
		await using var row = await Store.Say(on, "select named, revision, parts::text from robots where account = $1 and key = $2 and deleted is null", account, key).ExecuteReaderAsync();
		return await row.ReadAsync() ? new Robot(key, row.GetString(0), row.GetInt64(1), JsonSerializer.Deserialize<JsonElement>(row.GetString(2))) : null;
	});

	/// Its new revision, or null if it's been changed since they saw it.
	public Task<long?> Put(long account, string key, Putting to) => store.Whole<long?>(async on => {
		var name = (to.Name ?? "").Trim();
		if (!Key().IsMatch(key) || name == "" || name.Length > NAME || name.Any(char.IsControl) || !IsRobot(to.Parts)) throw new Trouble("That isn't a robot");
		var (revision, _) = await Hold(on, account);
		if (await Now(on, account, key) is var now && now != to.Base) return null;
		if (now == 0 && (long)(await Store.Say(on, "select count(*) from robots where account = $1 and deleted is null", account).ExecuteScalarAsync())! >= SLOTS)
			throw new Trouble($"Your account has {SLOTS} robots already");
		await Store.Say(on, """
			insert into robots (account, key, named, parts, revision) values ($1, $2, $3, $4::jsonb, $5)
			on conflict (account, key) do update set named = $3, parts = $4::jsonb, revision = $5, changed = now(), deleted = null
			""", account, key, name, to.Parts.GetRawText(), revision + 1).ExecuteNonQueryAsync();
		return await Changed(on, account);
	});

	/// Whether it's gone. False if it's been changed since they saw it.
	public Task<bool> Remove(long account, string key, long seen) => store.Whole(async on => {
		await Hold(on, account);
		var now = await Now(on, account, key);
		if (now == 0) return true;
		if (now != seen) return false;
		await Store.Say(on, "update robots set deleted = now() where account = $1 and key = $2", account, key).ExecuteNonQueryAsync();
		await Store.Say(on, "delete from robots where account = $1 and deleted < now() - $2", account, MISSED).ExecuteNonQueryAsync();
		await Changed(on, account);
		return true;
	});

	public Task<bool> Arrange(long account, string[] order) => store.Whole(async on => {
		if (order == null || order.Length > SLOTS * 2 || order.Any(key => key == null || !Key().IsMatch(key))) throw new Trouble("That isn't an order");
		await Hold(on, account);
		await Store.Say(on, "update accounts set robot_order = $2 where id = $1", account, order).ExecuteNonQueryAsync();
		await Changed(on, account);
		return true;
	});

	// Nothing else can change their garage till this has finished
	static async Task<(long, string[])> Hold(NpgsqlConnection on, long account) {
		await using var row = await Store.Say(on, "select garage, robot_order from accounts where id = $1 for update", account).ExecuteReaderAsync();
		return await row.ReadAsync() ? (row.GetInt64(0), row.GetFieldValue<string[]>(1)) : throw new Trouble("There's no such account");
	}

	static async Task<long> Now(NpgsqlConnection on, long account, string key) =>
		await Store.Say(on, "select revision from robots where account = $1 and key = $2 and deleted is null", account, key).ExecuteScalarAsync() as long? ?? 0;

	static async Task<long> Changed(NpgsqlConnection on, long account) =>
		(long)(await Store.Say(on, "update accounts set garage = garage + 1 where id = $1 returning garage", account).ExecuteScalarAsync())!;

	// Only that it's the right sort of thing. The game drops whatever breaks its rules when it opens one, whoever it's from
	static bool IsRobot(JsonElement parts) => parts.ValueKind == JsonValueKind.Array && parts.GetArrayLength() is > 0 and <= ROWS && parts.EnumerateArray().All(row =>
		row.ValueKind == JsonValueKind.Array && row.GetArrayLength() is 1 or 3 or 6 && row.EnumerateArray().All(one => one.ValueKind == JsonValueKind.Number && one.TryGetInt32(out var number) && Math.Abs((long)number) <= FAR));
}
