# Changelog

<details>
<summary><b>🇹🇷 Türkçe</b></summary>

## Sürüm geçmişi

### v2.1

#### Yeni özellikler

- **Boş UEFI:NTFS sürücü:** İmaj seçmeden yalnızca önyükleme altyapısı hazırlanır: gizli UEFI:NTFS bölümü ve boş bir NTFS (ya da exFAT) bölümü. Kendi dosyalarınızı ve araçlarınızı sonradan kopyalarsınız. MBR seçildiğinde `\bootmgr` dosyasını yükleyen BIOS önyükleme kodu da yazılır ve günlükte denetlenir; böylece `bootmgr` kopyalandığında sürücü BIOS'ta da açılır.
- **Yeni diller:** Almanca, Fransızca, İspanyolca, Felemenkçe, Rusça ve Ukraynaca.

#### Düzeltmeler

- Bazı dillerde başlık, alt başlık ve açıklama metinlerinin alanına sığmayıp kesilmesi düzeltildi.
- İtalyancada iptal sorusundaki satır sonu düzeltildi ([garf02](https://github.com/garf02) ile birlikte).
- Korece çevirilerde terim birliği sağlandı ve metinler netleştirildi ([VenusGirl](https://github.com/VenusGirl)).

### v2.0

#### Yeni özellikler

- **Ek ISO'lar (WinPE / Windows):** Önyüklenebilir disk modunda aynı USB'ye birden fazla WinPE ve Windows kurulum ISO'su eklenebilir (çoklu önyüklemeli USB). Her ISO, BIOS ve UEFI önyükleme menüsünde ayrı bir girdi olarak görünür.
  - Birden fazla WinPE içeren ISO'larda (ör. Sergei Strelec) menüye hangi WinPE'lerin ekleneceği **Girdiler** penceresinden seçilir. Seçilmeyenlerin WIM dosyaları kopyalanmaz.
  - ISO'daki BIOS araçları (MemTest86+, Grub4Dos, MHDD, Victoria vb.) BIOS önyükleme menüsüne eklenebilir.
  - WIM dosyaları ISO'daki yollarıyla kopyalanır, böylece ISO'nun kendi menüleri (ör. Strelec'in Grub4Dos menüsü) çalışmaya devam eder. Aynı yolda başka bir dosya varsa WIM yeniden adlandırılır.
  - Ana imajın menü adı, varsayılan girdi ve menü bekleme süresi (0–999 saniye; 0 = menü gösterilmez) ayarlanabilir.
  - Girdilerin menüdeki sırası değiştirilebilir.
- **Birden fazla Windows kurulumu:** Ek olarak eklenen her Windows kurulum ISO'su kendi `install.wim` / `install.esd` dosyasını kurar. Windows 11 gereksinim atlatma ve katılımsız kurulum seçenekleri bu ISO'lara da uygulanır.
- **USB → ISO:** WinBoot Studio ile hazırlanmış bir USB'den (ek ISO'lar dahil) BIOS ve UEFI'de açılan bir ISO dosyası oluşturulur.
  - Sürücünün WinBoot Studio ile hazırlanıp hazırlanmadığı denetlenir. Windows To Go sürücülerinden ve bölümleri sonradan değiştirilmiş sürücülerden ISO oluşturulmaz.
  - Gerekli dosyalar varsa ISO, "Press any key to boot from CD or DVD" uyarısı olmadan açılır.
- **Virüsten koruma engeli:** Virüsten korumanın engellediği dosyalar (bazı WinPE araçları) işlemi durdurmaz; atlanır, günlüğe yazılır ve işlem sonunda kaç dosyanın atlandığı bildirilir.
- **Açık tema:** Sağ üstteki güneş / ay simgesiyle açık ve koyu tema arasında geçiş yapılır. Seçim bir sonraki açılışta da kullanılır.
- **Diller:** İtalyanca ve Korece dil dosyalarına v2'nin yeni özelliklerinin metinleri eklendi.

#### İyileştirmeler

- Günlük penceresi yeni satırları canlı olarak takip eder; yukarı kaydırılmışsa okunan yerde kalır.
- Hakkında penceresindeki "Nasıl kullanılır" metni yeni özelliklere göre güncellendi.
- Arayüz metinleri sadeleştirildi.

#### Düzeltmeler

- Ek Windows 10 kurulum ISO'larında (ör. LTSC) kurulumun `<ProductKey>` ayarını okuyamadığını bildirip durması düzeltildi.
- Ek Windows kurulum ISO'larında kurulumun `install.wim` dosyasını bulamaması ("medya sürücüsü eksik" uyarısı) düzeltildi. Her kurulum artık kendi klasöründen başlatılır.

### v1.0

- İlk sürüm: Windows kurulum, WinPE ve Windows To Go için önyüklenebilir USB oluşturma; Otomatik, FAT32 + NTFS ve UEFI:NTFS bölüm yapıları; MBR / GPT; Windows 11 gereksinim atlatma ve katılımsız kurulum seçenekleri; Türkçe ve İngilizce arayüz.
- Katkılar: Korece ([VenusGirl](https://github.com/VenusGirl)) ve İtalyanca ([garf02](https://github.com/garf02)) çeviriler.

</details>

<details>
<summary><b>🇬🇧 English</b></summary>

## Version history

### v2.1

#### New features

- **Empty UEFI:NTFS drive:** prepares only the boot structure, without an image: the hidden UEFI:NTFS partition and an empty NTFS (or exFAT) partition. You copy your own files and tools afterwards. With MBR, BIOS boot code that loads `\bootmgr` is written too and checked in the log, so the drive also boots on BIOS once `bootmgr` is copied there.
- **New languages:** German, French, Spanish, Dutch, Russian and Ukrainian.

#### Fixes

- Titles, subtitles and hints that were cut off in some languages now fit.
- The line break in the Italian cancel question was fixed (together with [garf02](https://github.com/garf02)).
- Korean translations: consistent terms and clearer messages ([VenusGirl](https://github.com/VenusGirl)).

### v2.0

#### New features

- **Extra ISOs (WinPE / Windows):** in Bootable disk mode, several WinPE and Windows Setup ISOs can be put on the same USB drive (multiboot USB). Each ISO gets its own entry in the BIOS and UEFI boot menu.
  - For ISOs with several WinPEs (e.g. Sergei Strelec), the **Entries** window chooses which of them go to the menu. The WIM files of the others are not copied.
  - The ISO's BIOS tools (MemTest86+, Grub4Dos, MHDD, Victoria, ...) can be added to the BIOS boot menu.
  - WIM files are copied with their path in the ISO, so the ISO's own menus (e.g. Strelec's Grub4Dos menu) keep working. If another file already uses that path, the WIM is renamed.
  - The main image's menu name, the default entry and the menu timeout (0–999 seconds; 0 = no menu) can be set.
  - The order of the entries in the menu can be changed.
- **Several Windows installations:** every extra Windows Setup ISO installs its own `install.wim` / `install.esd`. The Windows 11 requirement bypass and the unattended setup options apply to these ISOs as well.
- **USB → ISO:** makes an ISO file that boots on BIOS and UEFI from a USB drive prepared with WinBoot Studio (extra ISOs included).
  - The drive is checked to have been made by WinBoot Studio. Windows To Go drives and drives whose partitions were changed afterwards are refused.
  - When the needed files are there, the ISO boots without the "Press any key to boot from CD or DVD" prompt.
- **Antivirus blocks:** files blocked by the antivirus (some WinPE tools) no longer stop the job; they are skipped, written to the log, and the number of skipped files is shown at the end.
- **Light theme:** switch between the light and dark theme with the sun / moon icon at the top right. The choice is kept for the next start.
- **Languages:** the Italian and Korean language files got the texts of the new v2 features.

#### Improvements

- The log window follows new lines live; when scrolled up, it stays where you are reading.
- The "How to use" text in the About window covers the new features.
- The user interface texts were simplified.

#### Fixes

- Extra Windows 10 Setup ISOs (e.g. LTSC) no longer stop with an error that the `<ProductKey>` setting can not be read.
- Extra Windows Setup ISOs no longer fail to find their `install.wim` (the "media driver missing" prompt). Every Setup now starts from its own folder.

### v1.0

- First release: bootable USB drives for Windows Setup, WinPE and Windows To Go; Automatic, FAT32 + NTFS and UEFI:NTFS partition layouts; MBR / GPT; Windows 11 requirement bypass and unattended setup options; Turkish and English user interface.
- Contributions: Korean ([VenusGirl](https://github.com/VenusGirl)) and Italian ([garf02](https://github.com/garf02)) translations.

</details>
