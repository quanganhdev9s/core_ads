/// Global ad request configuration.
class AdsRequestConfig {
  /// Creates ad request configuration.
  const AdsRequestConfig({
    this.testDeviceIds = const <String>[],
    this.maxAdContentRating,
    this.ageRestrictedTreatment,
    @Deprecated('Use ageRestrictedTreatment instead.')
    this.tagForChildDirectedTreatment,
    @Deprecated('Use ageRestrictedTreatment instead.')
    this.tagForUnderAgeOfConsent,
  });

  /// Device IDs that should receive test ads.
  final List<String> testDeviceIds;

  /// Maximum content rating allowed for ads.
  final AdsMaxAdContentRating? maxAdContentRating;

  /// Age treatment applied to every ad request (Google's
  /// `RequestConfiguration.ageRestrictedTreatment`).
  ///
  /// Null leaves the setting unsent. Consult legal counsel to pick the
  /// treatment: Google applies child or teen ad serving protections from it.
  /// See https://developers.google.com/admob/flutter/targeting#set_the_age_treatment.
  final AdsAgeRestrictedTreatment? ageRestrictedTreatment;

  /// Whether requests should be treated as child-directed.
  ///
  /// `true` is sent as [AdsAgeRestrictedTreatment.child], following Google's
  /// migration table.
  @Deprecated('Use ageRestrictedTreatment instead.')
  final bool? tagForChildDirectedTreatment;

  /// Whether requests should be treated as under age of consent.
  ///
  /// `true` is sent as [AdsAgeRestrictedTreatment.child], following Google's
  /// migration table.
  @Deprecated('Use ageRestrictedTreatment instead.')
  final bool? tagForUnderAgeOfConsent;

  /// Age treatment actually sent to the SDK, or null when nothing is set.
  ///
  /// The deprecated flags map as in Google's migration table: `true` is
  /// [AdsAgeRestrictedTreatment.child], `false` is
  /// [AdsAgeRestrictedTreatment.unspecified]. When they disagree with
  /// [ageRestrictedTreatment], the most conservative treatment wins, as Google
  /// does when both settings reach the SDK: child, then teen, then unspecified.
  AdsAgeRestrictedTreatment? get resolvedAgeRestrictedTreatment {
    // ignore: deprecated_member_use_from_same_package
    final legacy = [tagForChildDirectedTreatment, tagForUnderAgeOfConsent]
        .whereType<bool>()
        .map(
          (tagged) => tagged
              ? AdsAgeRestrictedTreatment.child
              : AdsAgeRestrictedTreatment.unspecified,
        );
    final candidates = [?ageRestrictedTreatment, ...legacy];
    if (candidates.isEmpty) return null;
    return candidates.reduce(
      (strictest, next) => next.index > strictest.index ? next : strictest,
    );
  }
}

/// Age treatment for ad requests, from the least to the most protective.
///
/// The declaration order matters: a later value is more conservative.
enum AdsAgeRestrictedTreatment {
  /// No specific age treatment applies.
  unspecified,

  /// Teen age treatment.
  teen,

  /// Child age treatment.
  child,
}

/// Maximum ad content rating.
enum AdsMaxAdContentRating {
  /// General audiences.
  g,

  /// Parental guidance.
  pg,

  /// Teen.
  t,

  /// Mature audiences.
  ma,
}
