using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace AfetNet.Web.Controllers;

public class YetkiDenemesi
{
    public string Baslik { get; set; } = "";
    public string Sql { get; set; } = "";
    public bool Izinli { get; set; }
    public string? Mesaj { get; set; }
    public SorguSonucu? Ornek { get; set; }
}

/// <summary>
/// "Ne gorebiliyorum?" sayfasi: ayni sorgulari giris yapan kullaniciyla calistirir
/// ve veritabaninin hangilerine izin verdigini gosterir. Sunum demosu icin.
/// Degistirme denemeleri WHERE 1 = 0 ile yapilir: yetki kontrol edilir ama hicbir satir degismez.
/// </summary>
public class YetkiController : TemelController
{
    public YetkiController(Db db) : base(db) { }

    private static readonly (string Baslik, string Sql, bool Okuma)[] Denemeler =
    {
        ("Afetzede tablosu (tüm kolonlar)",        "SELECT * FROM afetzede LIMIT 1", true),
        ("Afetzede TC kimlik kolonu",              "SELECT afetzede_id, tc_kimlik FROM afetzede LIMIT 1", true),
        ("Afetzede zararsız kolonlar",             "SELECT afetzede_id, alan_id, cinsiyet FROM afetzede LIMIT 1", true),
        ("Maskeli afetzede görünümü",              "SELECT * FROM v_afetzede_maskeli LIMIT 1", true),
        ("Bağışçı tablosu (ham)",                  "SELECT * FROM bagisci LIMIT 1", true),
        ("Maskeli bağışçı görünümü",               "SELECT * FROM v_bagisci_maskeli LIMIT 1", true),
        ("İlçe istatistikleri",                    "SELECT * FROM v_ilce_ozet LIMIT 1", true),
        ("Kendi teslimatlarım (satır bazlı)",      "SELECT * FROM v_teslimatlarim LIMIT 1", true),
        ("Talep silme",                            "DELETE FROM ihtiyac_talebi WHERE 1 = 0", false),
        ("Bağış stoğunu değiştirme",               "UPDATE bagis SET kalan_miktar = kalan_miktar WHERE 1 = 0", false),
        ("Talebin durumunu elle değiştirme",       "UPDATE ihtiyac_talebi SET durum = durum WHERE 1 = 0", false),
    };

    public async Task<IActionResult> Index()
    {
        var liste = new List<YetkiDenemesi>();
        foreach (var (baslik, sql, okuma) in Denemeler)
        {
            var d = new YetkiDenemesi { Baslik = baslik, Sql = sql };
            if (okuma)
            {
                var s = await Db.SorguAsync(sql);
                d.Izinli = s.Basarili;
                d.Mesaj = s.Hata;
                d.Ornek = s.Basarili ? s : null;
            }
            else
            {
                var s = await Db.IslemAsync(sql);
                d.Izinli = s.Basarili;
                d.Mesaj = s.Hata;
            }
            liste.Add(d);
        }

        ViewBag.Yetkiler = await Db.SorguAsync("SHOW GRANTS");
        return View(liste);
    }
}
