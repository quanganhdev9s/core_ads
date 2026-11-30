# WorkManager (kéo vào qua Google Mobile Ads) tạo Room database bằng reflection.
# R8 của AGP 9 gỡ constructor của lớp sinh ra (WorkDatabase_Impl) nên bản release
# crash lúc khởi động: "Failed to create an instance of androidx.work.impl.WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
