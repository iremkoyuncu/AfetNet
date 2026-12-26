using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace AfetNet.Web.Controllers;

public class PanelModel
{
    public SorguSonucu Ozet { get; set; } = new();
    public SorguSonucu Alanlar { get; set; } = new();
    public SorguSonucu Stok { get; set; } = new();
    public SorguSonucu Ilceler { get; set; } = new();
}

public class PanelController : TemelController
{
    public PanelController(Db db) : base(db) { }

    public async Task<IActionResult> Index()
    {
        if (Rol == Oturum.Gonullu)
            return RedirectToAction("Index", "Gonullu");

        var m = new PanelModel
        {
            // Ust kartlar: tamamen view'lardan hesaplanir (kisisel veri yok)
            Ozet = await Db.SorguAsync(@"
                SELECT (SELECT SUM(mevcut_kisi) FROM v_alan_doluluk)                     AS afetzede,
                       (SELECT COUNT(*) FROM v_alan_doluluk WHERE doluluk_durumu <> 'KAPALI') AS aktif_alan,
                       (SELECT COUNT(*) FROM v_alan_doluluk WHERE doluluk_durumu IN ('DOLU','KRITIK')) AS kritik_alan,
                       (SELECT SUM(bekleyen_talep) FROM v_stok_durumu)                   AS bekleyen_miktar"),

            Alanlar = await Db.SorguAsync(@"
                SELECT alan_adi, il_adi, ilce_adi, kapasite, mevcut_kisi, doluluk_yuzde, doluluk_durumu
                  FROM v_alan_doluluk
                 ORDER BY doluluk_yuzde DESC
                 LIMIT 12"),

            Stok = await Db.SorguAsync(@"
                SELECT kategori_adi AS kategori, urun_adi AS urun, depodaki_kalan, bekleyen_talep, stok_durumu
                  FROM v_stok_durumu
                 ORDER BY (depodaki_kalan - bekleyen_talep) ASC
                 LIMIT 10"),

            Ilceler = await Db.SorguAsync(@"
                SELECT il_adi AS il, ilce_adi AS ilce, afetzede_sayisi, bekleyen_talep, karsilanma_orani
                  FROM v_ilce_ozet
                 ORDER BY bekleyen_talep DESC
                 LIMIT 10"),
        };

        return View(m);
    }

    public IActionResult Hata() => View();
}
