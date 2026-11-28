import bucket.{ErrorObject, S3Error}
import bucket/complete_multipart_upload
import bucket/create_bucket
import bucket/create_multipart_upload
import bucket/delete_bucket
import bucket/delete_object
import bucket/delete_objects
import bucket/get_object
import bucket/head_bucket
import bucket/head_object
import bucket/list_buckets.{ListAllMyBucketsResult}
import bucket/list_objects
import bucket/put_object
import bucket/upload_part
import gleam/httpc
import gleam/list
import gleam/option
import gleam/uri
import gleeunit
import helpers

pub fn main() {
  gleeunit.main()
}

pub fn list_buckets_bad_creds_test() {
  let assert Ok(res) =
    list_buckets.request()
    |> list_buckets.build(helpers.bad_creds)
    |> httpc.send_bits
  let assert Error(res) = list_buckets.response(res)
  let assert S3Error(
    http_status:,
    error: ErrorObject(code:, message:, request_id:, resource:),
  ) = res

  assert http_status == 403

  assert code == "InvalidAccessKeyId"

  assert message
    == "The Access Key Id you provided does not exist in our records."

  assert request_id != ""

  assert resource == "/"
}

pub fn list_buckets_test() {
  helpers.delete_existing_buckets()

  let assert Ok(res) =
    list_buckets.request()
    |> list_buckets.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(res) = list_buckets.response(res)
  assert res
    == ListAllMyBucketsResult(buckets: [], continuation_token: option.None)

  helpers.create_bucket("bucket1")
  helpers.create_bucket("bucket2")
  helpers.create_bucket("bucket3")

  let assert Ok(res) =
    list_buckets.request()
    |> list_buckets.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(res) = list_buckets.response(res)
  assert res.continuation_token == option.None
  assert list.map(res.buckets, fn(b) { b.name })
    == ["bucket3", "bucket2", "bucket1"]
}

pub fn create_bucket_test() {
  helpers.delete_existing_buckets()

  let req =
    create_bucket.request(name: "bucket1")
    |> create_bucket.build(helpers.creds)
  assert req.body
    == <<
      "<CreateBucketConfiguration xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\">":utf8,
      "<LocationConstraint>us-east-1</LocationConstraint>":utf8,
      "</CreateBucketConfiguration>":utf8,
    >>
  let assert Ok(res) = httpc.send_bits(req)
  let assert Ok(Nil) = create_bucket.response(res)

  let assert Ok(res) =
    create_bucket.request(name: "bucket2")
    |> create_bucket.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(Nil) = create_bucket.response(res)

  assert helpers.get_existing_bucket_names() == ["bucket2", "bucket1"]
}

pub fn create_bucket_invalid_test() {
  helpers.delete_existing_buckets()

  let req =
    create_bucket.request(name: uri.percent_encode("%%%"))
    |> create_bucket.build(helpers.creds)
  assert req.body
    == <<
      "<CreateBucketConfiguration xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\">":utf8,
      "<LocationConstraint>us-east-1</LocationConstraint>":utf8,
      "</CreateBucketConfiguration>":utf8,
    >>
  let assert Ok(res) = httpc.send_bits(req)
  let assert Error(S3Error(
    http_status: 400,
    error: ErrorObject(code: "InvalidBucketName", ..),
  )) = create_bucket.response(res)

  assert helpers.get_existing_bucket_names() == []
}

pub fn create_bucket_already_created_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket1")

  let req =
    create_bucket.request(name: "bucket1")
    |> create_bucket.build(helpers.creds)
  assert req.body
    == <<
      "<CreateBucketConfiguration xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\">":utf8,
      "<LocationConstraint>us-east-1</LocationConstraint>":utf8,
      "</CreateBucketConfiguration>":utf8,
    >>
  let assert Ok(res) = httpc.send_bits(req)
  let assert Error(S3Error(
    http_status: 409,
    error: ErrorObject(code: "BucketAlreadyOwnedByYou", ..),
  )) = create_bucket.response(res)

  assert helpers.get_existing_bucket_names() == ["bucket1"]
}

pub fn delete_test() {
  helpers.delete_existing_buckets()

  helpers.create_bucket("bucket1")
  helpers.create_bucket("bucket2")
  helpers.create_bucket("bucket3")

  let assert Ok(res) =
    delete_bucket.request(name: "bucket2")
    |> delete_bucket.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(Nil) = delete_bucket.response(res)

  assert helpers.get_existing_bucket_names() == ["bucket3", "bucket1"]

  let assert Ok(res) =
    delete_bucket.request(name: "bucket3")
    |> delete_bucket.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(Nil) = delete_bucket.response(res)

  assert helpers.get_existing_bucket_names() == ["bucket1"]
}

pub fn delete_not_found_test() {
  helpers.delete_existing_buckets()

  let assert Ok(res) =
    delete_bucket.request(name: "bucket1")
    |> delete_bucket.build(helpers.creds)
    |> httpc.send_bits
  let assert Error(S3Error(
    http_status: 404,
    error: ErrorObject(code: "NoSuchBucket", ..),
  )) = delete_bucket.response(res)
}

pub fn put_object_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")

  let assert Ok(res) =
    put_object.request(bucket: "bucket", key: "my/object/1", body: <<
      "Hello, Joe!":utf8,
    >>)
    |> put_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(put_object.PutObjectResult(etag:)) = put_object.response(res)
  assert etag != ""
}

pub fn list_objects_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")
  helpers.create_object("bucket", "o/1", <<"one":utf8>>)
  helpers.create_object("bucket", "o/2", <<"two":utf8>>)
  helpers.create_object("bucket", "o/3", <<"three":utf8>>)

  let req =
    list_objects.request("bucket")
    |> list_objects.build(helpers.creds)

  assert req.query == option.Some("list-type=2")
  let assert Ok(res) = httpc.send_bits(req)
  let assert Ok(list_objects.ListObjectsResult(
    is_truncated: False,
    contents: [object3, object2, object1],
  )) = list_objects.response(res)

  let assert list_objects.Object(key: "o/1", last_modified:, etag:, size: 3) =
    object1
  assert etag != ""
  assert last_modified != ""
  let assert list_objects.Object(key: "o/2", size: 3, ..) = object2
  let assert list_objects.Object(key: "o/3", size: 5, ..) = object3
}

pub fn delete_objects_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")
  helpers.create_object("bucket", "o/1", <<"one":utf8>>)
  helpers.create_object("bucket", "o/2", <<"two":utf8>>)
  helpers.create_object("bucket", "o/3", <<"three":utf8>>)

  let assert Ok(res) =
    delete_objects.request("bucket", [
      delete_objects.ObjectIdentifier(key: "o/1", version_id: option.None),
      delete_objects.ObjectIdentifier(key: "o/2", version_id: option.None),
      delete_objects.ObjectIdentifier(key: "o/3", version_id: option.None),
    ])
    |> delete_objects.build(helpers.creds)
    |> httpc.send_bits

  let assert Ok([
    Ok(delete_objects.Deleted(key: "o/1", version_id: "")),
    Ok(delete_objects.Deleted(key: "o/2", version_id: "")),
    Ok(delete_objects.Deleted(key: "o/3", version_id: "")),
  ]) = delete_objects.response(res)
}

pub fn head_bucket_not_found_test() {
  helpers.delete_existing_buckets()

  let assert Ok(res) =
    head_bucket.request("bucket")
    |> head_bucket.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(False) = head_bucket.response(res)
}

pub fn head_bucket_found_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")

  let assert Ok(res) =
    head_bucket.request("bucket")
    |> head_bucket.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(True) = head_bucket.response(res)
}

pub fn head_object_bucket_not_found_test() {
  helpers.delete_existing_buckets()

  let assert Ok(res) =
    head_object.request("bucket", "key")
    |> head_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(head_object.NotFound) = head_object.response(res)
}

pub fn head_object_object_not_found_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")

  let assert Ok(res) =
    head_object.request("bucket", "key")
    |> head_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(head_object.NotFound) = head_object.response(res)
}

pub fn head_object_found_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")
  helpers.create_object("bucket", "key", <<"yes":utf8>>)

  let assert Ok(res) =
    head_object.request("bucket", "key")
    |> head_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(head_object.Found) = head_object.response(res)
}

pub fn head_object_if_match_matching_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")
  helpers.create_object("bucket", "key", <<"yes":utf8>>)

  let assert Ok(res) =
    head_object.request("bucket", "key")
    |> head_object.if_match(etag: "a6105c0a611b41b08f1209506350279e")
    |> head_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(head_object.Found) = head_object.response(res)
}

pub fn head_object_if_match_not_matching_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")
  helpers.create_object("bucket", "key", <<"yes":utf8>>)

  let assert Ok(res) =
    head_object.request("bucket", "key")
    |> head_object.if_match(etag: "some-other-etag")
    |> head_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(head_object.PreconditionFailed) = head_object.response(res)
}

pub fn get_object_bucket_not_found_test() {
  helpers.delete_existing_buckets()

  let assert Ok(res) =
    get_object.request("bucket", "key")
    |> get_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(get_object.NotFound) = get_object.response(res)
}

pub fn get_object_object_not_found_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")

  let assert Ok(res) =
    get_object.request("bucket", "key")
    |> get_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(get_object.NotFound) = get_object.response(res)
}

pub fn get_object_found_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")
  helpers.create_object("bucket", "key", <<"yes":utf8>>)

  let assert Ok(res) =
    get_object.request("bucket", "key")
    |> get_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(get_object.Found(<<"yes":utf8>>)) = get_object.response(res)
}

pub fn delete_object_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")
  helpers.create_object("bucket", "key", <<"ok":utf8>>)

  assert helpers.does_object_exist("bucket", "key")

  let assert Ok(res) =
    delete_object.request(bucket: "bucket", key: "key")
    |> delete_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(Nil) = delete_object.response(res)

  assert !helpers.does_object_exist("bucket", "key")
}

pub fn delete_object_not_found_test() {
  helpers.delete_existing_buckets()
  helpers.create_bucket("bucket")

  let assert Ok(res) =
    delete_object.request(bucket: "bucket", key: "key")
    |> delete_object.build(helpers.creds)
    |> httpc.send_bits
  let assert Ok(Nil) = delete_object.response(res)
}

pub fn virtual_hosted_style_list_buckets_test() {
  let creds =
    bucket.credentials("t3.storage.dev", "access", "secret")
    |> bucket.with_addressing_style(bucket.VirtualHostedStyle)

  let req = list_buckets.request() |> list_buckets.build(creds)
  assert req.host == "t3.storage.dev"
  assert req.path == ""
  assert list.key_find(req.headers, "host") == Ok("t3.storage.dev")
}

pub fn virtual_hosted_style_bucket_operations_test() {
  let creds =
    bucket.credentials("t3.storage.dev", "access", "secret")
    |> bucket.with_addressing_style(bucket.VirtualHostedStyle)

  let req =
    create_bucket.request(name: "my-bucket") |> create_bucket.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    delete_bucket.request(name: "my-bucket") |> delete_bucket.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req = head_bucket.request(name: "my-bucket") |> head_bucket.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req = list_objects.request("my-bucket") |> list_objects.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    delete_objects.request("my-bucket", [
      delete_objects.ObjectIdentifier(key: "a", version_id: option.None),
    ])
    |> delete_objects.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")
}

pub fn virtual_hosted_style_object_operations_test() {
  let creds =
    bucket.credentials("t3.storage.dev", "access", "secret")
    |> bucket.with_addressing_style(bucket.VirtualHostedStyle)
  let key = "dir/sub/file.txt"

  let req =
    get_object.request(bucket: "my-bucket", key:) |> get_object.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/dir/sub/file.txt"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    put_object.request(bucket: "my-bucket", key:, body: <<"hi":utf8>>)
    |> put_object.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/dir/sub/file.txt"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    head_object.request(bucket: "my-bucket", key:) |> head_object.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/dir/sub/file.txt"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    delete_object.request(bucket: "my-bucket", key:)
    |> delete_object.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/dir/sub/file.txt"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    create_multipart_upload.request(bucket: "my-bucket", key:)
    |> create_multipart_upload.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/dir/sub/file.txt"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    upload_part.request(
      bucket: "my-bucket",
      key:,
      upload_id: "upload-1",
      part_number: 1,
      body: <<"part":utf8>>,
    )
    |> upload_part.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/dir/sub/file.txt"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")

  let req =
    complete_multipart_upload.request(
      bucket: "my-bucket",
      key:,
      upload_id: "upload-1",
      parts: [complete_multipart_upload.Part(part_number: 1, etag: "abc")],
    )
    |> complete_multipart_upload.build(creds)
  assert req.host == "my-bucket.t3.storage.dev"
  assert req.path == "/dir/sub/file.txt"
  assert list.key_find(req.headers, "host") == Ok("my-bucket.t3.storage.dev")
}

pub fn virtual_hosted_style_unsafe_bucket_falls_back_to_path_style_test() {
  let creds =
    bucket.credentials("t3.storage.dev", "access", "secret")
    |> bucket.with_addressing_style(bucket.VirtualHostedStyle)

  let req =
    get_object.request(bucket: "evil.example/", key: "k")
    |> get_object.build(creds)
  assert req.host == "t3.storage.dev"
  assert req.path == "/evil.example//k"

  let req =
    head_bucket.request(name: "a@evil.example?") |> head_bucket.build(creds)
  assert req.host == "t3.storage.dev"
  assert req.path == "/a@evil.example?"

  let req = head_bucket.request(name: "") |> head_bucket.build(creds)
  assert req.host == "t3.storage.dev"
}
