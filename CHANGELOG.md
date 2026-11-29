# Changelog

## v2.0.0 - 2026-11-29

- Added support for virtual-hosted-style S3 addressing.

## v1.5.0 - 2026-07-06

- `list_objects` now requests the `ListObjectsV2` API, fixing pagination for
  servers that provide the v1 API unless v2 is explicitly requested.

## v1.4.0 - 2025-11-24

- Added the `with_session_token` function.

## v1.3.0 - 2025-07-31

- Relaxed `gleam_http` requirement.

## v1.2.0 - 2024-12-07

- Updated for `gleam_stdlib` v0.45.0.

## v1.1.0 - 2024-10-20

- Added support for `CreateMultipartUpload`, `UploadPart` and
  `CompleteMultipartUpload` operations.

## v1.0.0 - 2024-09-04

- Initial release with create_bucket, delete_bucket, delete_object,
  delete_objects, get_object, head_bucket, head_object, list_buckets,
  list_objects, and put_object.
