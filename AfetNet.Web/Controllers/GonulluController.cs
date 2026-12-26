using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace AfetNet.Web.Controllers;

public class GonulluModel
{
    public SorguSonucu Teslimatlar { get; set; } = new();
    public SorguSonucu Gorevler { get; set; } = new();
}

public class GonulluController : TemelController
{
    public GonulluController(Db db) : base(db) { }

    /// <summary>Satir bazli yetki: v_teslimatlarim / v_gorevlerim sadece giris yapanin kayitlarini dondurur.</summary>
    public async Task<IActionResult> Index()
    {
        var m = new GonulluModel
        {
            Teslimatlar = await Db.SorguAsync(@"
                SELECT teslimat_id, durum, alan_adi, adres, urun_adi, miktar, birim, alici, teslimat_tarihi
                  FROM v_teslimatlarim
                 ORDER BY (durum = 'YOLDA') DESC, teslimat_tarihi DESC
                 LIMIT 100"),
            Gorevler = await Db.SorguAsync(@"
                SELECT gorev_id, gorev_turu, durum, alan_adi, baslangic, bitis
                  FROM v_gorevlerim
                 ORDER BY baslangic DESC
                 LIMIT 50"),
        };
        return View(m);
    }

    /// <summary>sp_teslimatimi_tamamla: gonullu sadece KENDI teslimatini kapatabilir.</summary>
    [HttpPost]
    public async Task<IActionResult> Tamamla(int id)
    {
        var s = await Db.ProsedurAsync("sp_teslimatimi_tamamla", Array.Empty<string>(), ("teslimat", id));
        Bildir(s, $"#{id} numaralı teslimat 'teslim edildi' olarak işaretlendi.");
        return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> GorevAta()
    {
        ViewBag.Alanlar = await Db.SorguAsync(@"
            SELECT ta.alan_id, CONCAT(il.il_adi, ' / ', ic.ilce_adi, ' - ', ta.alan_adi) AS ad
              FROM toplanma_alani ta
              JOIN ilce ic ON ic.ilce_id = ta.ilce_id
              JOIN il      ON il.il_id   = ic.il_id
             WHERE ta.durum <> 'KAPALI'
             ORDER BY il.il_adi, ic.ilce_adi, ta.alan_adi");
        return View();
    }

    /// <summary>sp_gonullu_gorev_ata: uzmanligi uyan en az yuklu gonullu secilir.</summary>
    [HttpPost]
    public async Task<IActionResult> GorevAta(int alanId, string gorevTuru)
    {
        var s = await Db.ProsedurAsync("sp_gonullu_gorev_ata", new[] { "gonullu", "gorev" },
            ("alan", alanId), ("tur", gorevTuru));
        Bildir(s, $"Görev #{s.Ciktilar.GetValueOrDefault("gorev")} oluşturuldu ve " +
                  $"#{s.Ciktilar.GetValueOrDefault("gonullu")} numaralı gönüllüye atandı.");
        return RedirectToAction(nameof(GorevAta));
    }
}
