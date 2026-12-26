using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace AfetNet.Web.Controllers;

public class HesapController : Controller
{
    private readonly Db _db;

    public HesapController(Db db) => _db = db;

    [HttpGet]
    public IActionResult Giris() => View();

    [HttpPost]
    public async Task<IActionResult> Giris(string kullanici, string sifre)
    {
        if (string.IsNullOrWhiteSpace(kullanici))
        {
            ViewBag.Hata = "Kullanıcı adı boş olamaz.";
            return View();
        }

        var (basarili, rol, hata) = await _db.GirisDeneAsync(kullanici.Trim(), sifre ?? "");
        if (!basarili)
        {
            ViewBag.Hata = hata;
            ViewBag.KullaniciAdi = kullanici;
            return View();
        }

        HttpContext.Session.SetString(Oturum.Kullanici, kullanici.Trim());
        HttpContext.Session.SetString(Oturum.Sifre, sifre ?? "");
        HttpContext.Session.SetString(Oturum.Rol, rol!);

        return rol == Oturum.Gonullu
            ? RedirectToAction("Index", "Gonullu")
            : RedirectToAction("Index", "Panel");
    }

    [HttpPost]
    public IActionResult Cikis()
    {
        HttpContext.Session.Clear();
        return RedirectToAction(nameof(Giris));
    }
}
