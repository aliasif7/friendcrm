import assert from "node:assert/strict";
import { appVersionPayload } from "./appVersion";

const withUpdate = appVersionPayload({
  MIN_IOS_BUILD_NUMBER: 14,
  MIN_ANDROID_BUILD_NUMBER: 3,
  IOS_UPDATE_URL: "itms-beta://",
  ANDROID_UPDATE_URL:
    "https://play.google.com/store/apps/details?id=com.friendcrm.friend_crm",
});

assert.deepEqual(withUpdate, {
  ios: { minBuildNumber: 14, updateUrl: "itms-beta://" },
  android: {
    minBuildNumber: 3,
    updateUrl:
      "https://play.google.com/store/apps/details?id=com.friendcrm.friend_crm",
  },
});

const open = appVersionPayload({
  MIN_IOS_BUILD_NUMBER: 0,
  MIN_ANDROID_BUILD_NUMBER: 0,
  IOS_UPDATE_URL: "itms-beta://",
  ANDROID_UPDATE_URL: "",
});

assert.equal(open.ios.minBuildNumber, 0);
assert.equal(open.android.updateUrl, null);

console.log("appVersion payload ok");
