# Ads Show

Tai lieu nay mo ta co che show fullscreen ads hien tai cua package.

Khi thay doi bat ky logic nao lien quan den cac phan sau, cap nhat file nay
trong cung thay doi:

- `CoreAds.showInterstitial`
- `CoreAds.showRewarded`
- `CoreAds.showRewardedInterstitial`
- `CoreAds.showAppOpen`
- `CoreAds.canShow`
- `CoreAds.handleAppResume`
- cac fullscreen manager trong `lib/src/ads/**`
- `FullscreenAdController`
- `AdPlacement.preloadAfterShow`

## Pham Vi

Show operation chi ap dung cho fullscreen ads:

- interstitial
- rewarded
- rewarded interstitial
- app open

Banner va native khong co show operation rieng. Hai format nay duoc load va
render qua widget `AdsBanner` hoac `AdsNative`.

## Dieu Kien Duoc Show

Mot fullscreen placement chi show khi manager dang co status `ready`.

Neu ad chua ready, package tra:

```dart
AdResult.failure(AdFailure.notReady())
```

Luon preload truoc khi show:

```dart
final loadResult = await CoreAds.load(placement);
if (loadResult.isSuccess) {
  await CoreAds.showInterstitial(placement);
}
```

Co the check nhanh bang:

```dart
if (CoreAds.canShow(placement)) {
  await CoreAds.showInterstitial(placement);
}
```

`canShow` chi la snapshot tai thoi diem goi. App van phai xu ly `AdResult` cua
`show...()` vi trang thai co the thay doi ngay sau do.

Theo ad type:

- banner: luon `false`, vi banner render qua widget.
- native: luon `false`, vi native render qua widget.
- interstitial: `ready`, chua het han (1 gio), khong co fullscreen ad khac dang
  show, va cooldown hop le.
- rewarded: `ready`, chua het han (1 gio) va khong co fullscreen ad khac dang show.
- rewarded interstitial: `ready`, chua het han (1 gio) va khong co fullscreen ad
  khac dang show.
- app open: `ready`, chua expired, khong dang show, khong co fullscreen ad khac
  dang show, va cooldown hop le.

Neu can doi fullscreen gap sau khi da init:

```dart
CoreAds.updateFullscreenCooldown(
  const FullscreenAdCooldownConfig(
    interstitialInterval: Duration(seconds: 3),
    appOpenInterval: Duration(seconds: 10),
    interstitialAppOpenInterval: Duration(seconds: 10),
  ),
);
```

Gia tri moi duoc dung cho cac lan `canShow` va `show...()` tiep theo.

## Ket Qua Show

`show...()` tra `Future<AdResult<void>>`.

Voi Google Mobile Ads service hien tai:

- success duoc complete khi SDK bao fullscreen ad dismissed.
- failure duoc complete khi SDK bao failed-to-show hoac khi service throw.
- reward khong duoc suy ra tu `AdResult.success`; reward chi cap trong SDK
  reward callback.

Dieu nay giup caller biet show flow da ket thuc, nhung cac analytics callbacks
nhu `onShown`, `onImpression`, `onPaid`, `onClicked` van la event rieng.

## Show Interstitial

Ung dung goi:

```dart
await CoreAds.showInterstitial(placement);
// Lan bu Splash: bo qua cooldown cho rieng lan nay.
await CoreAds.showInterstitial(placement, ignoreCooldown: true);
// Inter Splash ve muon: lay ad cua splashInter truoc roi hien.
CoreAds.takeLoadedAd(placement, preferAdOf: splashInter);
await CoreAds.showInterstitial(placement);
```

Luong hien tai:

1. `CoreAds` kiem tra repository da initialize chua.
2. Repository kiem tra `placement.type == AdType.interstitial`.
3. Placement chua co ad thi repository lay ad chua hien cua placement inter
   khac cung chuoi ID (`CoreAds.takeLoadedAd`). `InterstitialManager` kiem tra
   status `ready`.
4. Manager kiem tra fullscreen cooldown (bo qua khi `ignoreCooldown`).
5. Manager acquire fullscreen lock.
6. Service show ad da cache, bat `FullscreenCoverWatch` (5 giay).
7. Service emit callbacks theo SDK lifecycle.
8. Manager release fullscreen lock.
9. Neu show success, manager mark shown va consume cache (ke ca lan
   `ignoreCooldown`: lan do van lam moc cooldown cho lan sau).
10. Neu `preloadAfterShow == true`, manager load lai trong background.

Sau show success, ad interstitial cu khong con reusable.

Ad lay tu placement khac (`takeLoadedAd`, `ADS_LOAD_AND_CACHE.md` muc "Lay Ad
Chua Dung Cua Placement Cung Chuoi ID" va "Inter Splash Ve Muon") da chuyen
han sang `placement` truoc khi hien: cooldown, fullscreen lock, mark shown,
`preloadAfterShow` va callback SDK (shown, impression, paid, dismissed) deu
tinh cho `placement`. `preferAdOf` (inter Splash ve muon): lay ad do truoc ca
khi placement da co ad; ad cua placement sang Splash. `AdScenarioController`
tu goi khi placement `type: inter` lap lai co ad Splash san. App Open, reward,
reward inter cung lay ad cua placement cung loai, cung chuoi ID khi chua co ad
(`showAppOpen`, `showRewarded`, `showRewardedInterstitial`).

### Quang cao bao hien ma khong phu man (5 giay)

Adapter mediation loi co the nhan lenh show (thuong con bao
`onAdShowedFullScreenContent`) ma khong co gi phu len app, va khong bao gio bao
dong. Khong xu ly thi luong toan man (`_flowActive`) va fullscreen lock bi giu
mai. Interstitial va App Open dung `FullscreenCoverWatch` (nhu
`SHOW_TIMEOUT_MS` cua base Android):

- coi la da phu khi app roi `resumed` (man quang cao che man Flutter lam app
  sang inactive / paused) hoac SDK bao impression;
- sau 5 giay chua phu: dispose ad, xoa khoi cache, emit failed va tra
  `fullscreen_not_covered`; callback den muon cua ad do bi bo qua;
- luong cua `AdScenarioController` bo luon native theo sau;
- luc goi show ma app khong o `resumed` (dang o nen) thi khong can thiep.

Rewarded / rewarded interstitial khong dung co che nay de khong lam mat thuong.
Chua kiem tren may iOS that viec lifecycle doi khi inter phu man (Android da
dung qua onPause cua Activity; iOS dua vao FlutterViewController bi che);
impression la duong du phong.

## Show Rewarded

Voi script quang cao (`AdScenarioController`), app goi `showRewardAds` khi
user bam xem (nhu `BaseActivity.showReward` cua base Android):

```dart
final result = await ads.showRewardAds(
  context,
  key,
  onRewardEarned: () {
    // Grant reward here.
  },
);
```

Luong (`lib/src/script/ad_scenario_controller_reward.dart`):

- placement tat / chua co tren web / Premium: tra `unavailable`, `failure`
  null, khong tai;
- dang co luong toan man khac (`_flowActive`, Welcome Back dang mo): tra
  `unavailable` voi `fullscreen_flow_active`; luong reward cung giu
  `_flowActive` nen inter goi trong luc reward cho cung bi tu choi;
- ad da `ready`: hien ngay, khong mo man cho;
- chua co: goi `CoreAds.load` va phu man `loading` (mac dinh
  `AdLoadingView`) qua `_FullscreenLoadingRoute`, Back khong dong; cho bang
  `_ReadyWait` toi da `readyTimeout` (mac dinh 15 giay).
  Chi man loading cua reward (`_openLoadingRoute(interactive: true)`, nhu
  `showReward` cua base Android) co `AdLoadingScreen` bao quanh `loading` cua
  app: nut dong (X) luon hien, `AdLoadingPrompt` giu trang thai; bam X thi
  `_loadOnScreen` tra `user_cancelled` (reward tra `skipped`, luot tai van
  chay tiep). Man loading cua inter / App Open / native khong co nut. Tai loi,
  het gio (`not_ready`) hoac mang chua ra internet (`offline`, man van mo de
  bao loi) thi man chuyen sang "Couldn't load ad" + Try again (`AdStrings.tryAgain`), Try again goi lai
  `CoreAds.load` va tinh lai han cho (`_ReadyWait.restart`), dong thi nhu X.
  Chi loi cau hinh (consent, ID test o production...) tra `unavailable` kem
  `failure` ngay.
  Luot tai khong bi huy, ad ve thi lan bam sau hien ngay;
- man cho nam duoi ad toi khi ad phu app (app roi `resumed`, nhu
  `FullscreenCoverWatch`) hoac lan hien ket thuc;
- ket qua: `rewarded` neu `onRewardEarned` da chay, `skipped` neu show xong ma
  chua nhan thuong, `unavailable` neu show loi;
- khong bi `step` va khoang nghi chan; hien xong khong loi thi ghi moc
  interstitial (muc Cooldown, muc 9 cua `UPDATE_1.0.1.md`), xem xong khong
  tai tiep.

Goi thang `CoreAds` (chi hien ad da tai san):

```dart
await CoreAds.showRewarded(
  placement: placement,
  onRewardEarned: () {
    // Grant reward here.
  },
);
```

`onRewardEarned` chi duoc goi khi SDK xac nhan user earned reward. Khong grant
reward dua tren `AdResult.success` rieng le.

`AdResult.success` cua show rewarded nghia la show flow hoan tat thanh cong theo
manager/service. Reward callback van la nguon dung de cap phan thuong.

Rewarded ad dung fullscreen lock, nen khong show de len interstitial, rewarded
interstitial hoac app open dang show.

## Show Rewarded Interstitial

Ung dung goi:

```dart
await CoreAds.showRewardedInterstitial(
  placement: placement,
  onRewardEarned: () {
    // Grant reward here.
  },
);
```

Flow giong rewarded ad:

- can status `ready`.
- can acquire fullscreen lock.
- reward chi cap trong `onRewardEarned`.
- sau show success, cache bi consume.
- neu `preloadAfterShow == true`, manager load lai.

## Show App Open

Ung dung co the show thu cong:

```dart
await CoreAds.showAppOpen(placement);
```

`AppOpenManager` co them cac check rieng:

- neu dang show app open: tra failure `already_showing`.
- neu status khong `ready`: tra failure `not_ready`.
- neu cached app open da het han: set status `failed` va tra failure `expired`.
- neu cooldown chua het: tra cooldown failure tu `FullscreenAdController`.
- neu fullscreen ad khac dang show: tra failure `fullscreen_ad_showing`.
- bao hien ma 5 giay khong phu man: `fullscreen_not_covered` (nhu interstitial).

Mac dinh app open cache het han sau 60 phut.

## Handle App Resume

Ung dung co the dung lifecycle helper:

```dart
final observer = AdsAppLifecycleObserver(
  appOpenPlacement: placement,
);

observer.attach();
observer.detach();
```

Hoac goi thu cong:

```dart
await CoreAds.handleAppResume(placement);
```

Flow resume:

- neu app open dang show hoac dang load: tra success ngay va khong lam gi them.
- neu chua ready: load app open moi.
- neu ready nhung expired: set failed roi load lai.
- neu ready va con han: show app open.

`AdScenarioController` (resume theo script) khi mat mang:

- chua co ad tai san va `AdsNetwork.isOnline` sai: khong mo man cho App Open,
  khong mo Welcome Back;
- con duong mang (`hasInternet` dung): van tai chay nen, ad ve nam cache cho
  lan quay lai sau;
- da co ad tai san: mo va hien nhu thuong;
- Welcome Back mac dinh khong cho 3 giay khi `isOnline` sai.

Chua co ad tai san va moi ad cua resume (inter / App Open / native) dang nghi
sau no-fill (`CoreAds.loadBackoffRemaining` > 0): cung khong mo man cho / Welcome
Back, khong gui request. Het nghi thi lan quay lai sau tai nhu thuong.

Man cho mac dinh (`loading`): `showFullscreenAds`, `showOnboardingAds` va
`startResumeAds` mac dinh `AdLoadingView` (`showRewardAds` cung vay, kem nut X /
Try again, xem Show Rewarded); `showSplashAds` mac dinh `null` (man Splash van
hien trong luc cho). Native Onboarding cho tren man nen cua native
(`breakRoute.showLoading`), native toi thi thay man cho tren cung route. Man
cho cua inter / App Open / native khong co nut, `PopScope(canPop: false)` chan Back: user khong tu dong duoc, man tu go khi
ad phu app (`onShown`), tai loi hoac het `readyTimeout`. App truyen
`loading: null` thi khong mo man cho: luong cho tren man cu, user van bam duoc
va ad bat len khi tai xong trong han.

Han cho mac dinh (`readyTimeout`): `showFullscreenAds` va `showOnboardingAds`
5 giay (`defaultFullscreenReadyTimeout`), resume 5 giay, `showRewardAds` 15
giay, `showSplashAds` 0 (app truyen `splash_timeout_ms`). `Duration.zero` = cho
toi khi tai xong hoac loi. Het han chi thoi cho, luot tai van chay.

Moi luot cho ad cua `showFullscreenAds` / `showSplashAds` /
`showOnboardingAds` / resume (`_ReadyWait`) khong mo man `loading` khi
`isOnline` sai va dung ngay khi mang mat giua chung, tra `offline`. Luot tai
van chay tiep neu con duong mang.

Ad can cho dang nghi sau no-fill (xem `ADS_LOAD_AND_CACHE.md`, muc Nghi Sau
No-Fill): luot tai tra `backing_off` ngay, khong gui request. Luong khong mo man
`loading` cho ad do (inter, App Open, `fallback: skip` khi mot trong hai ad dang
nghi), khong mo man nen native duoi inter / App Open va khong cho native tren
man nen khi native dang nghi hoac da tai loi: inter van hien, native bo qua
(`nativeLoadFailure` = `backing_off`). Tranh mo roi dong route ngay (observer
dem man cua app, khoa chieu xoay cua man nen).

## Man Ad Toan Man Nam Tren Cung

Man loading va man native toan man mo tren Navigator goc
(`Navigator.of(context, rootNavigator: true)`): app co Navigator long (tab,
`ShellRoute`) thi van phu ca khung ngoai (thanh tab, banner). Welcome Back mo
tren `navigatorKey` app truyen vao `startResumeAds`. Widget app dat ngoai
Navigator goc (vd banner trong `MaterialApp.builder`) thi khong bi che.

Phan bung ra cua banner AdMob collapsible nam ngoai Flutter nen khong man
Flutter nao che duoc: man ad toan man mo len thi `AdsBanner` huy banner do (xem
muc duoi). Inter / App Open / reward la Activity / view controller rieng nen tu
che duoc.

## Banner Collapsible Bi UI Flutter De Len

Phan bung ra nam ngoai lop ve cua Flutter (Android: `PopupWindow`, cua so con
cua Activity; iOS: view SDK gan thang vao `UIWindow`), nen moi thu Flutter ve
sau deu nam duoi no. SDK chi dong no khi banner bi huy hoac user thu gon. Base
Android khong gap vi dialog va Activity moi la cua so rieng. Package chi dung
API cong khai: bi che thi huy banner, het che thi tai banner moi.

Chi chay voi `AdsBanner` co `config.collapsible`; banner thuong khong doi gi.

Nhan biet bi che (`_AdsBannerState`, `banner_cover_check.dart`):

- Route: `isAdRouteCovered` (`ModalRoute.isCurrent`, `TickerMode`). Goi trong
  `didChangeDependencies` (route bi de thi bo `AdWidget` ngay frame do) va sau
  moi frame (bat luc route cua o bat dau pop, khong co thong bao). Bi che theo
  route la ap dung ngay.
- Hit test: sau moi frame (`addPostFrameCallback` dang ky lai moi frame, khong
  tu tao frame) hit test 3 diem (1/4, 1/2, 3/4 be rong, giua chieu cao) cua dai
  banner bang `WidgetsBinding.hitTestInView`. Diem bi che khi thu trung tren
  cung khong thuoc banner va khong phai cha cua banner. Bi che khi ca 3 diem
  (trong man) bi che. Bat duoc dialog / sheet mo o Navigator goc khi o nam
  trong Navigator long, `OverlayEntry` nhan cham.
- `BannerCoverProbe` boc o: `RenderProxyBoxWithHitTestBehavior` translucent,
  luon co trong ket qua hit test khi khong co gi chan phia tren, ke ca luc o la
  khoang trong khong nhan cham (khong thi trung widget nam duoi o, vd list
  trong `Stack`, bi bao nham la che). Tra ve cho cha dung ket qua cua con nen
  cham van di nhu cu.
- Doi trang thai sau 2 lan doc lien tiep giong nhau; lan doc dau khac trang
  thai thi `scheduleFrame` de co lan doc thu 2 ca khi UI dung yen. Bo qua luc
  dang vuot back (`Navigator.userGestureInProgress`, route bi `IgnorePointer`
  nen diem trung man duoi), luc chua layout. O rong hay nam han ngoai man thi
  khong bi che.

Xu ly:

- Bi che: o bo `AdWidget`, giu khoang trong dung kich thuoc ad vua hien. Neu
  da gan ad thi sau frame goi `CoreAds.clear` (huy `BannerAd`), tru khi con
  `AdsBanner` khac cung placement dang khong bi che (vd man moi day len cung
  dung placement): ad chuyen sang o do qua `ExclusiveAdMount`.
- `CoreAds.clear` bao tai lai qua `AdsReloadNotifier`: o dang bi che thi hoan
  (`_reloadOnUncover`), het che moi tai. Refresh toi han luc bi che cung hoan
  (`_showing` tinh ca bi che); het che chi tai 1 lan.
- Het che: ad da bi huy thi tai banner moi; ad tai xong luc bi che (chua gan)
  thi gan luon, khong tai lai.
- Moi lan tai xong, ad chi duoc gan sau khi hit test (tu frame toi) xac nhan
  khong bi che. App o nen thi khong co frame nen ad cho toi khi app mo lai
  (khong gan roi bi Welcome Back de len ngay).
- Roi man: `dispose` xoa ad khoi cache (nhu `clearOnDispose`); da huy luc bat
  dau pop ma chua ai tai lai (`getStatus` la `idle`) thi khong xoa them lan nua.

Gioi han:

- Android: phan bung ra con hien mot chut sau khi UI che mo: o can 1 frame
  (hit test: 2 lan doc) de biet bi che, roi SDK Next-Gen go cua so popup
  ngay sau `AdView.destroy()`. Do tren emulator Android 17 va Android 9: khoang
  0,1-0,5 giay sau khi dialog / sheet / man khac bat dau mo. Emulator Android 9
  dang chay cham: cua so con toi ~2 giay, phan nhin thay mat tu truoc nhung
  cua so trong van nhan cham toi luc bi go. iOS go ngay.
- Package khong tu an cua so popup. Da thu an ngay truoc khi huy
  (`BannerPopupHider`, dat view goc popup `INVISIBLE`): do xen ke tren emulator
  Android 9, cua so mat cung luc voi ban khong an; chi tren may cham popup moi
  thoi nhan cham som hon 0,1-0,5 giay. Loi ich nho, lai phu thuoc ten lop noi
  bo cua SDK va reflection tren Android 7-9, nen da go (`UPDATE_1.0.1.md`
  muc 14).
- Khong tinh: UI khong nhan cham (toast `IgnorePointer`), UI chi de mot phan
  dai banner, o nam ngoai Navigator mo route (o o khung `ShellRoute` ma sheet
  mo tren Navigator long).
- Tinh nham (ton 1 request): `SnackBar` de len dai banner, trang boc
  `IgnorePointer` (diem trung modal barrier cua chinh route), man loading cua
  package truoc inter.
- Moi lan bi che ton 1 request banner moi; banner moi bung lai.

## Fullscreen Lock

Package dung mot fullscreen lock chung qua `FullscreenAdController`.

Muc tieu:

- khong co 2 fullscreen ads show cung luc.
- rewarded khong de len interstitial.
- app open khong de len interstitial, va nguoc lai.

Neu lock dang bi placement khac giu, show tra:

```text
fullscreen_ad_showing
```

Lock duoc release trong `finally`, ke ca khi service show fail/throw.

## Cooldown

Cooldown hien ap dung cho:

- interstitial -> interstitial
- app open -> app open
- interstitial <-> app open

Rewarded va rewarded interstitial khong bi cooldown chan (user tu bam xem),
nhung van dung fullscreen lock. Hien xong khong loi thi `markShown` ghi moc
interstitial (nhu base Android): interstitial sau do cho
`interstitialInterval`, app open cho `interstitialAppOpenInterval`.

Moi lan show thanh cong deu ghi moc, ke ca key nam trong danh sach ignore (nhu
base Android):

- `ignoredInterstitialPlacementKeys`: interstitial khong bi
  `interstitialInterval` chan, nhung van cho `interstitialAppOpenInterval`.
  `AdScenarioController` dien `<key>.inter` cua `inter_gap_ignore`.
- `ignoredAppOpenPlacementKeys`: app open khong bi khoang cach nao chan.
  `AdScenarioController` dien App Open cua placement `type: splash`.

Config:

```dart
FullscreenAdCooldownConfig(
  interstitialInterval: Duration(seconds: 7),
  appOpenInterval: Duration(seconds: 7),
  interstitialAppOpenInterval: Duration(seconds: 7),
);
```

Runtime update:

```dart
CoreAds.updateFullscreenCooldown(
  const FullscreenAdCooldownConfig(
    interstitialInterval: Duration(seconds: 3),
    appOpenInterval: Duration(seconds: 10),
    interstitialAppOpenInterval: Duration(seconds: 10),
  ),
);
```

Cooldown chi duoc mark sau show success.

`ignoreCooldown: true` (chi interstitial) bo qua check cooldown cho 1 lan show;
lan show van duoc mark. `AdScenarioController` dung no cho lan bu Splash
(`splash_fallback`), cung luc bo qua gap gate cua luong.

## Status Sau Khi Show

Sau show success:

- fullscreen ad da cache bi dispose/remove trong service callback.
- manager set status ve `idle`.
- neu `preloadAfterShow == true`, manager goi `load()` lai trong background.
- neu preload lai success, status ve `ready`.
- neu preload lai fail, status ve `failed`.

`show...()` tra ket qua show, khong doi preload sau show hoan tat.

Sau show failure:

- service dispose/remove ad neu SDK bao failed-to-show.
- manager set status `failed`.
- caller nhan `AdResult.failure(...)`.

`AdsLoadListener` khong emit cho toan bo show lifecycle. Listener nay chi the
hien load operation do app goi `CoreAds.load(...)`. Neu UI can trang thai cache
hien tai sau show/preload noi bo, doc:

```dart
CoreAds.getStatus(placement);
```

## Callbacks

Show lifecycle di qua `AdsCallbacks` trong `AdsConfig`:

- `onShown`
- `onDismissed`
- `onClicked`
- `onImpression`
- `onPaid`
- `onFailed`
- `onRewardEarned`

`onDismissed`, `onClicked`, `onImpression`, `onPaid` phu thuoc vao callback SDK
thuc te. Khong phai moi ad/show deu bat buoc co du tat ca event.

## Failure Codes Thuong Gap Khi Show

- `not_ready`: chua load, da consume sau show, hoac chua initialize.
- `invalid_placement_type`: goi sai API show cho placement type.
- `fullscreen_ad_showing`: dang co fullscreen ad khac show.
- `interstitial_cooldown_active`: interstitial cooldown chua het.
- `app_open_cooldown_active`: app open cooldown chua het.
- `interstitial_app_open_cooldown_active`: cooldown cheo interstitial/app open.
- `already_showing`: app open dang show.
- `expired`: ad da tai qua han dung (app open 60 phut; inter, rewarded,
  rewarded interstitial 1 gio). Ad cu da duoc giai phong; goi load de lay ad moi.
- `fullscreen_not_covered`: interstitial / App Open goi show xong 5 giay ma
  khong phu man (adapter loi). Ad da duoc giai phong.
- `offline`: khong cho ad vi mang chua ra internet (luong `AdScenarioController`),
  hoac lan tai truoc do bi chan vi mat mang.
- `backing_off`: chuoi ID cua placement vua khong ra ad va dang nghi
  (30 / 60 / 120 / 300 giay), khong gui request. Reward khong bao gio nghi.
- `unknown`: SDK throw hoac loi show khong map duoc.

## Nguyen Tac Khi Sua Show Logic

- Khong show khi status khong `ready`.
- Luon release fullscreen lock trong `finally`.
- Reward chi cap trong SDK reward callback.
- Sau fullscreen show success, cache cu phai duoc consume.
- Neu thay doi preload sau show, cap nhat ca `ADS_LOAD_AND_CACHE.md`.
- Neu them failure code show moi, cap nhat README va file nay.
