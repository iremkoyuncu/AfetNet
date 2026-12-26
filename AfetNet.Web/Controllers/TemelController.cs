using AfetNet.Web.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace AfetNet.Web.Controllers;

/// <summary>Giris gerektiren tum sayfalarin ortak atasi.</summary>
public abstract class TemelController : Controller
{
    protected readonly Db Db;

    protected TemelController(Db db) => Db = db;

    protected string? Rol => HttpContext.Session.GetString(Oturum.Rol);

    protected bool RolVar(params string[] roller) => Rol != null && roller.Contains(Rol);

    public override void OnActionExecuting(ActionExecutingContext context)
    {
        if (HttpContext.Session.GetString(Oturum.Kullanici) == null)
        {
            context.Result = RedirectToAction("Giris", "Hesap");
            return;
        }
        ViewBag.Kullanici = HttpContext.Session.GetString(Oturum.Kullanici);
        ViewBag.Rol = Rol;
        base.OnActionExecuting(context);
    }

    /// <summary>Bir sonraki sayfada gosterilecek bildirim.</summary>
    protected void Bildir(string mesaj, string tur = "success")
    {
        TempData["Bildirim"] = mesaj;
        TempData["BildirimTuru"] = tur;
    }

    protected void Bildir(IslemSonucu s, string basariMesaji)
    {
        if (s.Basarili) Bildir(basariMesaji, "success");
        else Bildir(s.Hata ?? "Bilinmeyen hata", s.YetkiHatasi ? "warning" : "danger");
    }
}
