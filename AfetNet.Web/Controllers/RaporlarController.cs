using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace AfetNet.Web.Controllers;

public class RaporlarModel
{
    public SorguSonucu Ilceler { get; set; } = new();
    public SorguSonucu Stok { get; set; } = new();
    public SorguSonucu Gonulluler { get; set; } = new();
    public SorguSonucu Bagiscilar { get; set; } = new();
}

public class RaporlarController : TemelController
{
    public RaporlarController(Db db) : base(db) { }

    public async Task<IActionResult> Index()
    {
        var m = new RaporlarModel
        {
            Ilceler = await Db.SorguAsync(@"
                SELECT il_adi AS il, ilce_adi AS ilce, alan_sayisi, afetzede_sayisi, talep_sayisi,
                       karsilanan_talep, bekleyen_talep, karsilanma_orani
                  FROM v_ilce_ozet ORDER BY il_adi, ilce_adi"),
            Stok = await Db.SorguAsync(@"
                SELECT kategori_adi AS kategori, urun_adi AS urun, birim, toplam_bagis, dagitilan,
                       depodaki_kalan, bekleyen_talep, stok_durumu
                  FROM v_stok_durumu ORDER BY kategori_adi, urun_adi"),
            Gonulluler = await Db.SorguAsync(@"
                SELECT gonullu, uzmanlik, tamamlanan_gorev, toplam_calisma_saati, teslimat_sayisi, teslim_edilen_urun
                  FROM v_gonullu_performans ORDER BY teslimat_sayisi DESC LIMIT 15"),
            Bagiscilar = await Db.SorguAsync(@"
                SELECT bagisci_turu, ad_unvan, kimlik_vergi_no, telefon, eposta, bagis_sayisi, toplam_bagis_miktari
                  FROM v_bagisci_maskeli ORDER BY toplam_bagis_miktari DESC LIMIT 15"),
        };
        return View(m);
    }
}
