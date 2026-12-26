-- =====================================================================
--  AfetNet - 03_fonksiyonlar.sql : Kullanici tanimli fonksiyonlar
--  (hocanin isteri: en az 2 kullanici tanimli fonksiyon -> burada 6 tane)
-- =====================================================================
--  1) fn_yas                  : dogum tarihinden yas
--  2) fn_aciliyet_skoru       : bir talebin 0-100 arasi aciliyet puani
--  3) fn_alan_doluluk_orani   : toplanma alaninin doluluk yuzdesi
--  4) fn_maskele_tc           : 12345678901 -> 123******01
--  5) fn_maskele_telefon      : 05321234567 -> 0532 *** ** 67
--  6) fn_maskele_ad           : Mehmet      -> M*****
-- =====================================================================
USE afetnet;

DROP FUNCTION IF EXISTS fn_yas;
DROP FUNCTION IF EXISTS fn_aciliyet_skoru;
DROP FUNCTION IF EXISTS fn_alan_doluluk_orani;
DROP FUNCTION IF EXISTS fn_maskele_tc;
DROP FUNCTION IF EXISTS fn_maskele_telefon;
DROP FUNCTION IF EXISTS fn_maskele_ad;

DELIMITER $$

-- ---------------------------------------------------------------------
-- 1) Yas hesaplama
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_yas(p_dogum_tarihi DATE)
RETURNS INT
NOT DETERMINISTIC          -- bugunun tarihine bagli
NO SQL
BEGIN
    RETURN TIMESTAMPDIFF(YEAR, p_dogum_tarihi, CURDATE());
END$$

-- ---------------------------------------------------------------------
-- 2) ACILIYET SKORU  (projenin kalbi)
--    Toplam 100 puan:
--      Urun kategorisi  : en fazla 40  (Ilac 40, Bebek 35, Gida 30 ...)
--      Yas              : en fazla 20  (0-5 yas ve 65+ : 20, 6-17 : 10)
--      Ozel durum       : en fazla 20  (hamile / kronik hasta 20, yarali / engelli 15)
--      Bekleme suresi   : en fazla 20  (her 12 saat bekleme +1 puan)
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_aciliyet_skoru(p_talep_id INT UNSIGNED)
RETURNS TINYINT UNSIGNED
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_kategori_puan INT DEFAULT 0;
    DECLARE v_yas           INT DEFAULT 30;
    DECLARE v_ozel_durum    VARCHAR(20) DEFAULT 'YOK';
    DECLARE v_bekleme_saat  INT DEFAULT 0;
    DECLARE v_skor          INT DEFAULT 0;

    SELECT k.oncelik_puani,
           fn_yas(a.dogum_tarihi),
           a.ozel_durum,
           TIMESTAMPDIFF(HOUR, t.talep_tarihi, NOW())
      INTO v_kategori_puan, v_yas, v_ozel_durum, v_bekleme_saat
      FROM ihtiyac_talebi t
      JOIN afetzede      a ON a.afetzede_id = t.afetzede_id
      JOIN urun          u ON u.urun_id     = t.urun_id
      JOIN urun_kategori k ON k.kategori_id = u.kategori_id
     WHERE t.talep_id = p_talep_id;

    SET v_skor = v_kategori_puan;

    SET v_skor = v_skor + CASE
        WHEN v_yas <= 5  OR v_yas >= 65 THEN 20
        WHEN v_yas <= 17               THEN 10
        ELSE 0 END;

    SET v_skor = v_skor + CASE v_ozel_durum
        WHEN 'HAMILE'       THEN 20
        WHEN 'KRONIK_HASTA' THEN 20
        WHEN 'YARALI'       THEN 15
        WHEN 'ENGELLI'      THEN 15
        ELSE 0 END;

    SET v_skor = v_skor + LEAST(20, FLOOR(GREATEST(v_bekleme_saat, 0) / 12));

    RETURN LEAST(v_skor, 100);
END$$

-- ---------------------------------------------------------------------
-- 3) Toplanma alani doluluk orani (%)
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_alan_doluluk_orani(p_alan_id INT UNSIGNED)
RETURNS DECIMAL(5,2)
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_kapasite INT DEFAULT 0;
    DECLARE v_mevcut   INT DEFAULT 0;

    SELECT kapasite INTO v_kapasite
      FROM toplanma_alani WHERE alan_id = p_alan_id;

    SELECT COUNT(*) INTO v_mevcut
      FROM afetzede WHERE alan_id = p_alan_id;

    IF v_kapasite IS NULL OR v_kapasite = 0 THEN
        RETURN NULL;
    END IF;

    RETURN ROUND(v_mevcut * 100.0 / v_kapasite, 2);
END$$

-- ---------------------------------------------------------------------
-- 4) TC kimlik maskeleme : ilk 3 ve son 2 hane gorunur
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_maskele_tc(p_tc CHAR(11))
RETURNS CHAR(11)
DETERMINISTIC
NO SQL
BEGIN
    IF p_tc IS NULL THEN RETURN NULL; END IF;
    RETURN CONCAT(LEFT(p_tc, 3), '******', RIGHT(p_tc, 2));
END$$

-- ---------------------------------------------------------------------
-- 5) Telefon maskeleme : operator kodu ve son 2 hane gorunur
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_maskele_telefon(p_tel VARCHAR(15))
RETURNS VARCHAR(20)
DETERMINISTIC
NO SQL
BEGIN
    IF p_tel IS NULL THEN RETURN NULL; END IF;
    RETURN CONCAT(LEFT(p_tel, 4), ' *** ** ', RIGHT(p_tel, 2));
END$$

-- ---------------------------------------------------------------------
-- 6) Ad / soyad maskeleme : sadece ilk harf gorunur
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_maskele_ad(p_ad VARCHAR(50))
RETURNS VARCHAR(50)
DETERMINISTIC
NO SQL
BEGIN
    IF p_ad IS NULL OR CHAR_LENGTH(p_ad) = 0 THEN RETURN p_ad; END IF;
    RETURN CONCAT(LEFT(p_ad, 1), REPEAT('*', CHAR_LENGTH(p_ad) - 1));
END$$

DELIMITER ;

-- =====================================================================
--  TEST
-- =====================================================================
SELECT fn_maskele_tc('12345678901')      AS tc_maskeli,
       fn_maskele_telefon('05321234567') AS tel_maskeli,
       fn_maskele_ad('Mehmet')           AS ad_maskeli;

SELECT alan_id, alan_adi, kapasite,
       fn_alan_doluluk_orani(alan_id) AS doluluk_yuzde
  FROM toplanma_alani
 ORDER BY doluluk_yuzde DESC
 LIMIT 5;

SELECT talep_id, fn_aciliyet_skoru(talep_id) AS aciliyet
  FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR'
 ORDER BY aciliyet DESC
 LIMIT 5;
