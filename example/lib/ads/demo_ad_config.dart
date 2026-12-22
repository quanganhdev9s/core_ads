/// JSON example đang chạy: [demoAdConfigJson], `ads_profile` đổi được bằng
/// `--dart-define=DEMO_ADS_PROFILE=<0..3>` (3 để thử `native_check` thật: máy
/// ảo nhận quảng cáo mẫu nên package coi là máy test, đổi sang BASIC).
/// `--dart-define=DEMO_CUSTOM_UI=true`: `on_resume` dùng `custom_ui: true`, quay
/// lại app (bộ FULL) mở màn Welcome Back riêng của app (`DemoWelcomeBackScreen`)
/// thay màn mặc định của package.
String get demoAdConfigSource {
  const profile = String.fromEnvironment('DEMO_ADS_PROFILE');
  const customUi = bool.fromEnvironment('DEMO_CUSTOM_UI');
  var source = demoAdConfigJson;
  if (profile.isNotEmpty) {
    source = source.replaceFirst(
      '"ads_profile": 2,',
      '"ads_profile": $profile,',
    );
  }
  if (customUi) {
    source = source.replaceAll('"custom_ui": false', '"custom_ui": true');
  }
  return source;
}

/// Cấu hình quảng cáo dùng để sửa và test trực tiếp trong example.
///
/// Cùng cấu trúc với file JSON trên Remote Config (version 1). Khi cần test
/// một case, chỉnh JSON bên dưới rồi hot restart app. ID trong `ad_ids` là ID
/// test của Google; example chạy với `useTestIds` nên ID theo nền tảng do
/// `ScriptedDemoAds` cấp.
const String demoAdConfigJson = r'''
{
  "config_version": "demo",
  "version": 2,
  "ads_profile": 2,
  "settings": {
    "splash_timeout_ms": 8000,
    "splash_fallback": [
      "inter_language"
    ],
    "language_next_style": "icon",
    "language_next_delay_ms": 800,
    "language_show_loading": true,
    "onboarding_swipe": true,
    "onboarding_next_style": "icon",
    "onboarding_show_dots": true,
    "onboarding_indicator_position": "above",
    "onboarding_pages": {
      "4": {
        "next_style": "text",
        "indicator_position": "below"
      }
    },
    "onboarding_next_delay_ms": 0,
    "onboarding_full_close_button": "next"
  },
  "profiles": {
    "full": {
      "settings": {
        "inter_gap_ms": 10000,
        "open_inter_gap_ms": 15000,
        "open_gap_ms": 30000,
        "inter_gap_ignore": [
          "ads_splash",
          "inter_language",
          "inter_onboarding",
          "inter_test_orientation"
        ]
      },
      "placements": {
        "native_splash": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "cta_top_purple"
        },
        "ads_splash": {
          "type": "splash",
          "ad_type": "inter_then_native",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ],
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 5000
        },
        "native_language": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        },
        "native_language_2": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big2"
        },
        "native_language_small": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Tiny1"
        },
        "inter_language": {
          "type": "inter",
          "ad_type": "inter_then_native",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ],
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 3000
        },
        "native_onboarding_1": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_onboarding_2": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_onboarding_3": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_onboarding_4": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_full_onboarding": {
          "type": "onboarding",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 3000,
          "pages": [
            2
          ]
        },
        "inter_onboarding": {
          "type": "inter",
          "ad_type": "inter",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ]
          }
        },
        "on_resume": {
          "type": "resume",
          "ad_type": "inter_then_native",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ],
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full2",
          "wait_ms": 3000,
          "fallback": "show_available",
          "custom_ui": false
        },
        "native_welcome_back": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        },
        "banner_home": {
          "type": "banner",
          "ad_type": "native_as_banner_collap",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Collap1",
          "refresh_ms": 0,
          "open_ad_click_from": 2,
          "open_ad_percent": 50,
          "open_ad_percent_step": 5
        },
        "native_check": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Tiny1"
        },
        "native_home_feed": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "dark_card",
          "templates": [
            {
              "template": "dark_card",
              "desc": "Home"
            },
            {
              "template": "Small2",
              "desc": "Settings"
            }
          ]
        },
        "inter_home": {
          "type": "inter",
          "ad_type": "inter_then_native",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ],
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "step": 2
        },
        "native_get_start": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        },
        "native_get_start_2": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big2"
        },
        "banner_setting": {
          "type": "banner",
          "ad_type": "banner",
          "enable": false,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          }
        },
        "native_setting": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "setting_card_amber"
        },
        "ads_test_aoa": {
          "type": "splash",
          "ad_type": "aoa",
          "enable": true,
          "ad_ids": {
            "aoa": [
              "ca-app-pub-3940256099942544/9257395921"
            ]
          }
        },
        "ads_test_inter": {
          "type": "splash",
          "ad_type": "inter",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ]
          }
        },
        "inter_test_native_full": {
          "type": "inter",
          "ad_type": "native_as_inter",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 3000
        },
        "inter_test_orientation": {
          "type": "inter",
          "ad_type": "inter_then_native",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ],
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 3000
        },
        "banner_test_collapsible": {
          "type": "banner",
          "ad_type": "banner_collapsible",
          "enable": true,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          },
          "refresh_ms": 30000
        },
        "banner_test_native_banner": {
          "type": "banner",
          "ad_type": "banner",
          "enable": true,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          }
        },
        "banner_test_native_banner_collapsible": {
          "type": "banner",
          "ad_type": "banner_collapsible",
          "enable": true,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          },
          "collapsible_position": "top"
        },
        "banner_test_native": {
          "type": "banner",
          "ad_type": "native_as_banner",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Small2"
        },
        "native_test_collap": {
          "type": "banner",
          "ad_type": "native_as_banner_collap",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Collap1",
          "open_ad_click_from": 2,
          "open_ad_percent": 50,
          "open_ad_percent_step": 5,
          "collapsible_position": "top"
        },
        "native_test_collap_bottom": {
          "type": "banner",
          "ad_type": "native_as_banner_collap",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Collap1",
          "refresh_ms": 30000,
          "collapsible_position": "bottom"
        },
        "reward_test": {
          "type": "reward",
          "ad_type": "reward",
          "enable": true,
          "ad_ids": {
            "reward": [
              "ca-app-pub-3940256099942544/5224354917"
            ]
          }
        },
        "reward_inter_test": {
          "type": "reward_inter",
          "ad_type": "reward_inter",
          "enable": true,
          "ad_ids": {
            "reward_inter": [
              "ca-app-pub-3940256099942544/5354046379"
            ]
          }
        },
        "native_test_disabled": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        }
      }
    },
    "basic": {
      "settings": {
        "inter_gap_ms": 90000,
        "open_inter_gap_ms": 30000,
        "open_gap_ms": 90000
      },
      "placements": {
        "native_splash": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "cta_top_purple"
        },
        "ads_splash": {
          "type": "splash",
          "ad_type": "aoa",
          "enable": true,
          "ad_ids": {
            "aoa": [
              "ca-app-pub-3940256099942544/9257395921"
            ]
          }
        },
        "native_language": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        },
        "native_language_2": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big2"
        },
        "native_language_small": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Tiny1"
        },
        "inter_language": {
          "type": "inter",
          "ad_type": "inter_then_native",
          "enable": false,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ],
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 3000
        },
        "native_onboarding_1": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_onboarding_2": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_onboarding_3": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_onboarding_4": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big4"
        },
        "native_full_onboarding": {
          "type": "onboarding",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 3000,
          "pages": [
            2
          ]
        },
        "inter_onboarding": {
          "type": "inter",
          "ad_type": "inter",
          "enable": false,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ]
          }
        },
        "on_resume": {
          "type": "resume",
          "ad_type": "aoa",
          "enable": true,
          "ad_ids": {
            "aoa": [
              "ca-app-pub-3940256099942544/9257395921"
            ]
          },
          "custom_ui": false
        },
        "native_welcome_back": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        },
        "banner_home": {
          "type": "banner",
          "ad_type": "banner",
          "enable": true,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          }
        },
        "native_check": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Tiny1"
        },
        "native_home_feed": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "dark_card",
          "templates": [
            {
              "template": "dark_card",
              "desc": "Home"
            },
            {
              "template": "Small2",
              "desc": "Settings"
            }
          ]
        },
        "inter_home": {
          "type": "inter",
          "ad_type": "inter",
          "enable": true,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ]
          }
        },
        "native_get_start": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        },
        "native_get_start_2": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big2"
        },
        "banner_setting": {
          "type": "banner",
          "ad_type": "banner",
          "enable": true,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          }
        },
        "native_setting": {
          "type": "native",
          "ad_type": "native",
          "enable": true,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "setting_card_amber"
        },
        "ads_test_aoa": {
          "type": "splash",
          "ad_type": "aoa",
          "enable": false,
          "ad_ids": {
            "aoa": [
              "ca-app-pub-3940256099942544/9257395921"
            ]
          }
        },
        "ads_test_inter": {
          "type": "splash",
          "ad_type": "inter",
          "enable": false,
          "ad_ids": {
            "inter": [
              "ca-app-pub-3940256099942544/1033173712"
            ]
          }
        },
        "inter_test_native_full": {
          "type": "inter",
          "ad_type": "native_as_inter",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Full1",
          "wait_ms": 3000
        },
        "banner_test_collapsible": {
          "type": "banner",
          "ad_type": "banner_collapsible",
          "enable": false,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          },
          "refresh_ms": 30000
        },
        "banner_test_native_banner": {
          "type": "banner",
          "ad_type": "banner",
          "enable": false,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          }
        },
        "banner_test_native_banner_collapsible": {
          "type": "banner",
          "ad_type": "banner_collapsible",
          "enable": false,
          "ad_ids": {
            "banner": [
              "ca-app-pub-3940256099942544/6300978111"
            ]
          },
          "collapsible_position": "top"
        },
        "banner_test_native": {
          "type": "banner",
          "ad_type": "native_as_banner",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Small2"
        },
        "native_test_collap": {
          "type": "banner",
          "ad_type": "native_as_banner_collap",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Collap1",
          "open_ad_click_from": 2,
          "open_ad_percent": 50,
          "open_ad_percent_step": 5,
          "collapsible_position": "top"
        },
        "native_test_collap_bottom": {
          "type": "banner",
          "ad_type": "native_as_banner_collap",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Collap1",
          "refresh_ms": 30000,
          "collapsible_position": "bottom"
        },
        "reward_test": {
          "type": "reward",
          "ad_type": "reward",
          "enable": true,
          "ad_ids": {
            "reward": [
              "ca-app-pub-3940256099942544/5224354917"
            ]
          }
        },
        "reward_inter_test": {
          "type": "reward_inter",
          "ad_type": "reward_inter",
          "enable": true,
          "ad_ids": {
            "reward_inter": [
              "ca-app-pub-3940256099942544/5354046379"
            ]
          }
        },
        "native_test_disabled": {
          "type": "native",
          "ad_type": "native",
          "enable": false,
          "ad_ids": {
            "native": [
              "ca-app-pub-3940256099942544/2247696110"
            ]
          },
          "template": "Big1"
        }
      }
    }
  },
  "templates": {
    "cta_top_purple": {
      "base": "Big5",
      "cta_bg": {
        "angle": 0,
        "stops": [
          {"color": "#7B2FA6", "pos": 0},
          {"color": "#E0457B", "pos": 100}
        ]
      },
      "cta_corner_dp": 12,
      "card_bg": "#F6EEFB",
      "card_stroke": "#7B2FA6",
      "title_color": "#4A148C",
      "cta_height_dp": 52,
      "media_height_dp": 160
    },
    "dark_card": {
      "base": "Big1",
      "cta_bg": "#FFC107",
      "cta_text": "#000000",
      "card_bg": "#1E1E1E",
      "title_color": "#FFFFFF",
      "body_color": "#BBBBBB"
    },
    "setting_card_amber": {
      "base": "Big2",
      "cta_bg": "#FFC107"
    }
  }
}
''';
