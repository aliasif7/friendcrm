/** Public payload for GET /v1/app/version (and healthz min-build fields). */
export type AppVersionEnv = {
  MIN_IOS_BUILD_NUMBER: number;
  MIN_ANDROID_BUILD_NUMBER: number;
  IOS_UPDATE_URL: string;
  ANDROID_UPDATE_URL: string;
};

export function appVersionPayload(cfg: AppVersionEnv) {
  return {
    ios: {
      minBuildNumber: cfg.MIN_IOS_BUILD_NUMBER,
      updateUrl: cfg.IOS_UPDATE_URL,
    },
    android: {
      minBuildNumber: cfg.MIN_ANDROID_BUILD_NUMBER,
      updateUrl: cfg.ANDROID_UPDATE_URL || null,
    },
  };
}
