using MySqlConnector;

namespace AfetNet.Web.Services;

/// <summary>Bir sorgunun sonucu: kolonlar + satirlar, ya da hata.</summary>
public class SorguSonucu
{
    public List<string> Kolonlar { get; } = new();
    public List<object?[]> Satirlar { get; } = new();
    public string? Hata { get; set; }

    /// <summary>MySQL "yetkiniz yok" hatasi mi? (1142, 1143, 1370 ...)</summary>
    public bool YetkiHatasi { get; set; }

    public bool Basarili => Hata == null;

    public object? Deger(int satir, string kolon)
    {
        var i = Kolonlar.IndexOf(kolon);
        return i < 0 ? null : Satirlar[satir][i];
    }
}

/// <summary>Bir islemin (INSERT / CALL) sonucu.</summary>
public class IslemSonucu
{
    public bool Basarili { get; set; }
    public string? Hata { get; set; }
    public bool YetkiHatasi { get; set; }
    public Dictionary<string, object?> Ciktilar { get; } = new();
}

/// <summary>
/// Veritabani erisimi. ONEMLI: Uygulama tek bir "super kullanici" ile degil,
/// giris yapan kisinin KENDI MySQL kullanicisiyla baglanir. Boylece maskeleme ve
/// yetkileri uygulama degil, dogrudan veritabani uygular (07_yetkilendirme.sql).
/// </summary>
public class Db
{
    private static readonly int[] YetkiHataKodlari = { 1044, 1045, 1142, 1143, 1227, 1370 };

    private readonly IHttpContextAccessor _http;
    private readonly IConfiguration _cfg;

    public Db(IHttpContextAccessor http, IConfiguration cfg)
    {
        _http = http;
        _cfg = cfg;
    }

    public string BaglantiMetni(string kullanici, string sifre)
    {
        var b = new MySqlConnectionStringBuilder
        {
            Server = _cfg["Veritabani:Sunucu"] ?? "localhost",
            Port = uint.Parse(_cfg["Veritabani:Port"] ?? "3306"),
            Database = _cfg["Veritabani:Ad"] ?? "afetnet",
            UserID = kullanici,
            Password = sifre,
            CharacterSet = "utf8mb4",
            AllowUserVariables = true,   // CALL ... (@o_cikti) icin gerekli
            ConnectionTimeout = 5,
        };
        return b.ConnectionString;
    }

    private MySqlConnection Baglanti()
    {
        var s = _http.HttpContext!.Session;
        var k = s.GetString(Oturum.Kullanici) ?? throw new InvalidOperationException("Oturum yok");
        var p = s.GetString(Oturum.Sifre) ?? "";
        return new MySqlConnection(BaglantiMetni(k, p));
    }

    private static void HataYaz(MySqlException ex, out string mesaj, out bool yetki)
    {
        yetki = YetkiHataKodlari.Contains(ex.Number);
        mesaj = yetki
            ? "Veritabanı bu işlem için yetki vermiyor: " + ex.Message
            : ex.Message;
    }

    private static void ParametreEkle(MySqlCommand cmd, (string Ad, object? Deger)[] prm)
    {
        foreach (var (ad, deger) in prm)
            cmd.Parameters.AddWithValue("@" + ad, deger ?? DBNull.Value);
    }

    /// <summary>SELECT calistirir. Hata olursa exception firlatmaz, sonuca yazar.</summary>
    public async Task<SorguSonucu> SorguAsync(string sql, params (string Ad, object? Deger)[] prm)
    {
        var sonuc = new SorguSonucu();
        try
        {
            await using var con = Baglanti();
            await con.OpenAsync();
            await using var cmd = new MySqlCommand(sql, con);
            ParametreEkle(cmd, prm);
            await using var r = await cmd.ExecuteReaderAsync();
            for (int i = 0; i < r.FieldCount; i++)
                sonuc.Kolonlar.Add(r.GetName(i));
            while (await r.ReadAsync())
            {
                var satir = new object?[r.FieldCount];
                for (int i = 0; i < r.FieldCount; i++)
                    satir[i] = r.IsDBNull(i) ? null : r.GetValue(i);
                sonuc.Satirlar.Add(satir);
            }
        }
        catch (MySqlException ex)
        {
            HataYaz(ex, out var m, out var y);
            sonuc.Hata = m;
            sonuc.YetkiHatasi = y;
        }
        return sonuc;
    }

    /// <summary>INSERT / UPDATE / DELETE calistirir.</summary>
    public async Task<IslemSonucu> IslemAsync(string sql, params (string Ad, object? Deger)[] prm)
    {
        var sonuc = new IslemSonucu();
        try
        {
            await using var con = Baglanti();
            await con.OpenAsync();
            await using var cmd = new MySqlCommand(sql, con);
            ParametreEkle(cmd, prm);
            var etkilenen = await cmd.ExecuteNonQueryAsync();
            sonuc.Ciktilar["etkilenen"] = etkilenen;
            sonuc.Ciktilar["son_id"] = cmd.LastInsertedId;
            sonuc.Basarili = true;
        }
        catch (MySqlException ex)
        {
            HataYaz(ex, out var m, out var y);
            sonuc.Hata = m;
            sonuc.YetkiHatasi = y;
        }
        return sonuc;
    }

    /// <summary>
    /// Stored procedure cagirir: CALL sp(@giris1, @giris2, @o_cikti1, @o_cikti2)
    /// Prosedurlerimizde once IN, sonra OUT parametreleri vardir.
    /// </summary>
    public async Task<IslemSonucu> ProsedurAsync(string prosedur, string[] ciktilar,
                                                 params (string Ad, object? Deger)[] girisler)
    {
        var sonuc = new IslemSonucu();
        var argumanlar = girisler.Select(g => "@" + g.Ad)
                                 .Concat(ciktilar.Select(c => "@o_" + c));
        try
        {
            await using var con = Baglanti();
            await con.OpenAsync();

            await using (var cmd = new MySqlCommand($"CALL {prosedur}({string.Join(", ", argumanlar)})", con))
            {
                ParametreEkle(cmd, girisler);
                await cmd.ExecuteNonQueryAsync();
            }

            if (ciktilar.Length > 0)
            {
                var select = "SELECT " + string.Join(", ", ciktilar.Select(c => $"@o_{c} AS {c}"));
                await using var cmd2 = new MySqlCommand(select, con);
                await using var r = await cmd2.ExecuteReaderAsync();
                if (await r.ReadAsync())
                    for (int i = 0; i < r.FieldCount; i++)
                        sonuc.Ciktilar[r.GetName(i)] = r.IsDBNull(i) ? null : r.GetValue(i);
            }
            sonuc.Basarili = true;
        }
        catch (MySqlException ex)
        {
            HataYaz(ex, out var m, out var y);
            sonuc.Hata = m;
            sonuc.YetkiHatasi = y;
        }
        return sonuc;
    }

    /// <summary>Giris: baglanmayi dener, kullanicinin aktif MySQL rolunu dondurur.</summary>
    public async Task<(bool Basarili, string? Rol, string? Hata)> GirisDeneAsync(string kullanici, string sifre)
    {
        try
        {
            await using var con = new MySqlConnection(BaglantiMetni(kullanici, sifre));
            await con.OpenAsync();
            await using var cmd = new MySqlCommand("SELECT CURRENT_ROLE()", con);
            var rol = (await cmd.ExecuteScalarAsync())?.ToString() ?? "NONE";
            return (true, Oturum.RolCoz(rol), null);
        }
        catch (MySqlException ex)
        {
            var mesaj = ex.Number == 1045
                ? "Kullanıcı adı veya şifre hatalı."
                : "Veritabanına bağlanılamadı: " + ex.Message;
            return (false, null, mesaj);
        }
    }
}
