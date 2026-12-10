#!/usr/bin/env bash

# Requires protoc and protoc_plugin ^25.1.0 (dart pub global activate protoc_plugin 25.1.0)
# Well-known types (google/protobuf/*) come from package:protobuf and are not generated.
if [ ! -d "$PROTOBUF_INCLUDE" ]; then
  echo "Please set PROTOBUF_INCLUDE to protoc's include dir (containing google/protobuf/*.proto)."
  exit -1
fi
if [ ! -d "$GOOGLEAPIS" ]; then
  echo "Please set the GOOGLEAPIS environment variable to your clone of googleapis/googleapis."
  exit -1
fi
rm -rf lib/generated
mkdir -p lib/generated
PROTOC="protoc --dart_out=grpc:lib/generated -I$PROTOBUF_INCLUDE -I$GOOGLEAPIS"

$PROTOC $GOOGLEAPIS/google/rpc/status.proto



$PROTOC $GOOGLEAPIS/google/firestore/v1/aggregation_result.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/bloom_filter.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/common.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/document.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/firestore.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/query.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/write.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/explain_stats.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/pipeline.proto
$PROTOC $GOOGLEAPIS/google/firestore/v1/query_profile.proto

$PROTOC $GOOGLEAPIS/google/type/latlng.proto

dart format lib/generated
