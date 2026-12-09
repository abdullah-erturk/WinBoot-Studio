<a href="https://buymeacoffee.com/abdullaherturk" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a>

# WinBoot Studio

![Version](https://img.shields.io/badge/version-1.0-6366F1?style=for-the-badge)
![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4?style=for-the-badge&logo=windows11&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![.NET Framework](https://img.shields.io/badge/.NET%20Framework-4.x-512BD4?style=for-the-badge&logo=dotnet&logoColor=white)
![Languages](https://img.shields.io/badge/languages-TR%20%7C%20EN-38BDF8?style=for-the-badge)

![Single file](https://img.shields.io/badge/single%20file-no%20install-4ADE80?style=for-the-badge)
![Secure Boot](https://img.shields.io/badge/Secure%20Boot-supported-4ADE80?style=for-the-badge)
![BIOS + UEFI](https://img.shields.io/badge/boot-BIOS%20%2B%20UEFI-818CF8?style=for-the-badge)
![Windows To Go](https://img.shields.io/badge/Windows%20To%20Go-supported-818CF8?style=for-the-badge)
![UEFI:NTFS](https://img.shields.io/badge/UEFI%3ANTFS-GPLv2%2B-FBBF24?style=for-the-badge)

**Windows Kurulum, WinPE ve Windows To Go için önyüklenebilir USB oluşturucu**

**Bootable USB creator for Windows Setup, WinPE and Windows To Go**

![WinBoot Studio](images/en_main.png)

## Download Link / İndirme Bağlantısı:

[![Release](https://img.shields.io/badge/Release-v1.svg?style=flat)](https://github.com/abdullah-erturk/WinBoot-Studio/archive/refs/heads/main.zip)


<details>
<summary><b>🇹🇷 Türkçe</b></summary>

## Nedir?

WinBoot Studio, Windows kurulum ISO'larını, WinPE / kurtarma ISO'larını ve taşınabilir Windows'u (Windows To Go) USB belleğe yazan, tek dosyadan oluşan bir araçtır. Kurulum gerektirmez: `WinBoot-Studio.bat` dosyasını çalıştırmanız yeterlidir. Yönetici izni ister, istenmezse kendisi ister.

## Özellikler

- **Tek dosya:** Arayüz, dil dosyaları, `auto.cmd` ve UEFI:NTFS önyükleme imajı `WinBoot-Studio.bat` dosyasının içine gömülüdür. İnternet bağlantısı gerekmez.
- **Üç tür imaj:**
  - Windows kurulum ISO'su (Windows 10 / 11)
  - WinPE / önyüklenebilir ISO'lar (Hiren's, Strelec, kurtarma araçları vb.)
  - Çıkarılmış bir kurulum klasöründeki `install.wim` / `install.esd`
- **İmaj türü otomatik algılanır.** Program uygun modu ve bölüm yapısını kendisi seçer.
- **Üç bölüm yapısı**, üçü de Güvenli Önyükleme destekler:

  | Yapı | Açıklama |
  |---|---|
  | **Otomatik** (önerilen) | İmaja en uygun yapı seçilir. |
  | **FAT32 + NTFS** | Windows: önyükleme dosyaları gizli FAT32 bölüme, kurulum dosyaları NTFS bölüme yazılır (4 GB üstü `install.wim` sorun olmaz). WinPE: ISO FAT32 bölüme yazılır, kalan alan NTFS veri bölümü olur. |
  | **UEFI:NTFS** | Diskin sonunda küçük gizli bir UEFI:NTFS bölümü açılır, ISO'nun tamamı NTFS bölüme kopyalanır. 4 GB ve üstü dosya içeren imajlar için gereklidir. Rufus'tan farklı olarak ISO da otomatik yazılır. |

- **MBR veya GPT:** MBR hem BIOS hem UEFI'de, GPT yalnızca UEFI'de açılır.
- **Windows To Go:** Windows doğrudan USB'ye kurulur ve USB'den çalışır. Birden fazla sürüm varsa sürüm seçilir.
- **Windows kurulum seçenekleri:**
  - Windows 11 TPM 2.0, Güvenli Önyükleme ve RAM gereksinimlerini kaldırma. Anahtarlar hem `boot.wim` içindeki kayıt defterine (DISM ile) hem de `AutoUnattend.xml` dosyasına yazılır. Yerinde yükseltme için `auto.cmd` eklenir.
  - Çevrimiçi Microsoft hesabı gereksinimini kaldırma. Kurulum yerel hesap adını ve parolayı kendisi sorar, böylece aynı USB farklı bilgisayarlarda farklı adlarla kullanılabilir.
  - Belirli bir adla yerel hesap oluşturma, bu bilgisayarın bölge ayarlarını kullanma, gizlilik sorularını atlama, BitLocker otomatik şifrelemesini kapatma.
  - Windows To Go'nun dahili disklere erişimini engelleme.
  - Kendi `AutoUnattend.xml` dosyanızı kullanma.
- **Güvenlik:** Sistem ve önyükleme diskleri hiçbir zaman listelenmez. Silinecek disk ve tüm bölümleri yazmadan önce tek tek gösterilir. İmajın bulunduğu diske yazılmasına izin verilmez.
- **Kullanım kolaylığı:** USB takılıp çıkarıldığında liste kendiliğinden yenilenir. İlerleme, kalan süre, iptal ve kaydedilebilir bir günlük penceresi vardır.
- **Çoklu dil:** Türkçe ve İngilizce hazır; yeni diller kolayca eklenebilir (aşağıya bakın).

## Kullanım

1. USB belleği takın ve `WinBoot-Studio.bat` dosyasını çalıştırın.
2. **Gözat...** ile ISO'yu (ya da `install.wim` / `install.esd`) seçin.
3. **Hedef aygıt** listesinden USB'yi seçin. USB sabit diskler ve VHD/VHDX diskler ilgili anahtar açılınca listelenir.
4. **Mod**, **Bölüm yapısı**, **Bölüm düzeni** ve diğer seçenekleri belirleyin. Emin değilseniz Otomatik ve MBR uygundur.
5. **BAŞLAT** düğmesine basın, Windows kurulum seçeneklerini işaretleyin ve silme uyarısını onaylayın.

> ⚠️ Seçilen diskteki **tüm bölümler ve veriler silinir.**

![Seçenekler](images/tr_options.png)

## Gereksinimler

- Windows 10 veya Windows 11
- Yönetici izni
- Windows PowerShell 5.1 ve .NET Framework 4.x (Windows ile birlikte gelir)

## `src` klasörü (geliştiriciler ve çevirmenler için)

`WinBoot-Studio.bat` **üretilmiş bir dosyadır**; doğrudan düzenlenmez. Program `src` klasöründeki parçalardan `src\build.ps1` ile derlenir. Kullanıcıların yalnızca `WinBoot-Studio.bat` dosyasına ihtiyacı vardır; `src` klasörü çalışmak için gerekli değildir.

| Dosya / klasör | İçerik |
|---|---|
| `launcher.bat` | Dosyanın başındaki .bat satırları (betiği PowerShell ile başlatır) |
| `app.ps1` | Programın kendisi: pencere mantığı, disk işlemleri, otomatik kurulum dosyaları |
| `ui.cs` | Koyu tema ve arayüz denetimleri (C#; program açılırken bellekte derlenir) |
| `lang\*.ini` | Dil dosyaları, her dil için bir dosya (`en.ini` temel dildir) |
| `data\auto.cmd` | Windows 11 yerinde yükseltme yardımcısı |
| `data\uefi-ntfs.img` | UEFI:NTFS önyükleme bölümü imajı (değiştirilmemiş kopya) |
| `build.ps1` | Parçaları birleştirip `..\WinBoot-Studio.bat` dosyasını yazar |
| `drag-drop_build.ps1.bat` | Çift tıklayınca derlemeyi başlatır |

### Derleme

`src\drag-drop_build.ps1.bat` dosyasına çift tıklayın ya da:

```powershell
powershell -ExecutionPolicy Bypass -File src\build.ps1
```

Derleme betiği şunları denetler: eksik çeviriler (İngilizce kullanılır ve listelenir), çeviride unutulan `{0}` yer tutucuları, bilinmeyen veya iki kez yazılmış anahtarlar, `uefi-ntfs.img` dosyasının SHA-256 değeri ve sonucun PowerShell sözdizimi. Hata varsa dosya yazılmaz.

### Yeni dil eklemek

1. `src\lang\en.ini` dosyasını `de.ini`, `fr.ini`, `pt-br.ini` gibi bir dil koduyla kopyalayın.
2. Yalnızca `=` işaretinden sonraki değerleri çevirin; `langName` değerine dilin adını yazın.
3. Derlemeyi çalıştırın. Yeni dil, dil menüsüne kendiliğinden eklenir; Windows'un görüntüleme dili o dilse program açılışta onu seçer.

Kurallar her `.ini` dosyasının başında yazılıdır: `\n` yeni satırdır, başında veya sonunda boşluk kalması gereken değer `"çift tırnak"` içine alınır, çok satırlı metinler `<<<` ile `>>>` arasına yazılır.

## Teşekkür ve lisanslar

- **UEFI:NTFS** © Pete Batard, GPLv2 veya sonrası: <https://github.com/pbatard/uefi-ntfs>. İmaj [Rufus](https://github.com/pbatard/rufus/tree/master/res/uefi) deposundan değiştirilmeden alınmıştır.
- **auto.cmd:** AveYo / lzw29107 ([MediaCreationTool.bat](https://github.com/lzw29107/MediaCreationTool.bat))
- **Çalışmalarından faydalanılan kişiler:** @rpo, @freddie-o, @BAU & @abbodi1406, @mustafa-gotr (bensuslu11)

</details>

<details>
<summary><b>🇬🇧 English</b></summary>

![WinBoot Studio](images/en_main.png)

## What is it?

WinBoot Studio is a single-file tool that writes Windows Setup ISOs, WinPE / rescue ISOs and portable Windows (Windows To Go) to a USB drive. Nothing to install: just run `WinBoot-Studio.bat`. It needs administrator rights and asks for them by itself.

## Features

- **Single file:** the user interface, the language files, `auto.cmd` and the UEFI:NTFS boot image are all embedded in `WinBoot-Studio.bat`. No internet connection is needed.
- **Three kinds of images:**
  - Windows Setup ISOs (Windows 10 / 11)
  - WinPE / bootable ISOs (Hiren's, Strelec, rescue tools, ...)
  - `install.wim` / `install.esd` from an extracted setup folder
- **The image type is detected automatically,** and the program picks a suitable mode and partition layout.
- **Three partition layouts**, all of them work with Secure Boot:

  | Layout | Description |
  |---|---|
  | **Automatic** (recommended) | The best layout for the image is chosen. |
  | **FAT32 + NTFS** | Windows: boot files on a hidden FAT32 partition, setup files on NTFS (an `install.wim` over 4 GB is fine). WinPE: the ISO goes to FAT32, the rest of the drive becomes an NTFS data partition. |
  | **UEFI:NTFS** | A small hidden UEFI:NTFS partition at the end of the drive, the whole ISO is copied to NTFS. Needed for images with files of 4 GB or more. Unlike Rufus, the ISO is written automatically too. |

- **MBR or GPT:** MBR boots on BIOS and UEFI, GPT on UEFI only.
- **Windows To Go:** Windows is installed straight to the USB drive and runs from it. When the image has several editions, you choose one.
- **Windows setup options:**
  - Remove the Windows 11 TPM 2.0, Secure Boot and RAM requirements. The keys are written both into the registry inside `boot.wim` (with DISM) and into `AutoUnattend.xml`. `auto.cmd` is added for in-place upgrades.
  - Remove the online Microsoft account requirement. Windows Setup asks for the local account name and password itself, so the same USB drive can be used on different PCs with different names.
  - Create a local account with a given name, use this PC's regional settings, skip the privacy questions, turn off BitLocker automatic device encryption.
  - Prevent Windows To Go from accessing internal disks.
  - Use your own `AutoUnattend.xml`.
- **Safety:** system and boot disks are never listed. Before writing, the disk to be erased is shown with all of its partitions. Writing to the disk that holds the image is refused.
- **Convenience:** the device list refreshes itself when a USB drive is plugged in or removed. Progress, remaining time, cancel, and a log window that can be saved.
- **Multilingual:** English and Turkish included; new languages are easy to add (see below).

## Usage

1. Plug in the USB drive and run `WinBoot-Studio.bat`.
2. Click **Browse...** and choose the ISO (or `install.wim` / `install.esd`).
3. Select the USB drive under **Target device**. USB hard drives and VHD/VHDX disks are listed when the matching switch is on.
4. Choose **Mode**, **Partition layout**, **Partition scheme** and the other options. If unsure, Automatic and MBR are fine.
5. Click **START**, tick the Windows setup options you want and confirm the erase warning.

> ⚠️ **All partitions and data on the selected disk are erased.**

## Requirements

- Windows 10 or Windows 11
- Administrator rights
- Windows PowerShell 5.1 and .NET Framework 4.x (included with Windows)

## The `src` folder (for developers and translators)

`WinBoot-Studio.bat` is a **generated file**; do not edit it directly. It is built from the parts in the `src` folder by `src\build.ps1`. Users only need `WinBoot-Studio.bat`; the `src` folder is not needed to run the program.

| File / folder | Contents |
|---|---|
| `launcher.bat` | The batch lines at the top of the file (start the script with PowerShell) |
| `app.ps1` | The program itself: window logic, disk operations, unattend files |
| `ui.cs` | Dark theme and window controls (C#, compiled in memory when the program starts) |
| `lang\*.ini` | Language files, one per language (`en.ini` is the base language) |
| `data\auto.cmd` | Windows 11 in-place upgrade helper |
| `data\uefi-ntfs.img` | UEFI:NTFS boot partition image (unmodified copy) |
| `build.ps1` | Puts the parts together and writes `..\WinBoot-Studio.bat` |
| `drag-drop_build.ps1.bat` | Double-click to run the build |

### Building

Double-click `src\drag-drop_build.ps1.bat`, or run:

```powershell
powershell -ExecutionPolicy Bypass -File src\build.ps1
```

The build checks for missing translations (English is used and they are listed), `{0}` placeholders missing from a translation, unknown or duplicate keys, the SHA-256 of `uefi-ntfs.img`, and the PowerShell syntax of the result. Nothing is written if there is an error.

### Adding a language

1. Copy `src\lang\en.ini` to a file named after the language code, such as `de.ini`, `fr.ini` or `pt-br.ini`.
2. Translate only the values after `=`; put the name of the language in `langName`.
3. Run the build. The new language appears in the language menu by itself, and it is selected at start-up when it matches the Windows display language.

The rules are written at the top of every `.ini` file: `\n` starts a new line, a value that must keep leading or trailing spaces goes in `"double quotes"`, and multi-line texts go between `<<<` and `>>>`.

## Credits and licenses

- **UEFI:NTFS** © Pete Batard, GPLv2 or later: <https://github.com/pbatard/uefi-ntfs>. The image is taken unmodified from the [Rufus](https://github.com/pbatard/rufus/tree/master/res/uefi) repository.
- **auto.cmd:** AveYo / lzw29107 ([MediaCreationTool.bat](https://github.com/lzw29107/MediaCreationTool.bat))
- **Based on the work of:** @rpo, @freddie-o, @BAU & @abbodi1406, @mustafa-gotr (bensuslu11)

</details>

---

<div align="center">

Made with ❤️ by [Abdullah ERTÜRK](https://github.com/abdullah-erturk)

[🌐 erturk-dev.netlify.app](https://erturk-dev.netlify.app)  
  
</div>
