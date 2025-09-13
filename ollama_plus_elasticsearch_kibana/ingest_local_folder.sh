#!/bin/bash

set -e

# === Elasticsearch credentials – modify here ===
ES_USER="elastic"
ES_PASS="ZqkpxHHo"
# ==============================================

AUTH_HEADER=$(echo -n "$ES_USER:$ES_PASS" | base64)

# Step 0.1: Check available inference endpoints
echo ""
echo "🔍 Checking available inference models..."
curl --location --request GET "http://localhost:9200/_inference" \
  --header "Authorization: Basic $AUTH_HEADER" \
  --header "Content-Type: application/json"

# Step 0.2: Trigger loading of the e5 model
echo ""
echo "⚙️ Triggering warm-up of inference model .multilingual-e5-small-elasticsearch..."
curl --location --request POST "http://localhost:9200/_inference/text_embedding/.multilingual-e5-small-elasticsearch" \
  --header "Authorization: Basic $AUTH_HEADER" \
  --header "Content-Type: application/json" \
  --data '{
    "input": "are internet memes about deepseek sound investment advice?"
  }'
echo ""
echo "✅ Inference model initialized successfully!"
echo "--------------------------------------------"
echo "📌 Model: .multilingual-e5-small-elasticsearch"
echo "📌 Status: Embedding warm-up completed"
echo ""

# Step 2: Create the ingest pipeline 'lccm'
echo "🔧 Creating ingest pipeline 'lccm'..."
curl --location --request PUT "http://localhost:9200/_ingest/pipeline/lccm" \
  --header "Content-Type: application/json" \
  --header "Authorization: Basic $AUTH_HEADER" \
  --data '{
    "description": "Ingest pipeline created by file data visualizer",
    "processors": [
      {
        "attachment": {
          "field": "data",
          "remove_binary": true,
          "indexed_chars": -1
        }
      },
      {
        "set": {
          "field": "content",
          "copy_from": "attachment.content"
        }
      }
    ]
  }'
echo ""
echo "✅ Ingest pipeline created: lccm"
echo "--------------------------------------------"
echo "📦 Description: Attachment extraction + content enrichment"
echo ""

# Step 3: Create index 'cm_documents' with semantic mapping
echo "📘 Creating index 'cm_documents' with semantic mapping..."
curl --location --request PUT "http://localhost:9200/cm_documents" \
  --header "Content-Type: application/json" \
  --header "Authorization: Basic $AUTH_HEADER" \
  --data '{
    "mappings": {
      "properties": {
        "attachment": {
          "properties": {
            "content": { "type": "text" },
            "content_length": { "type": "long" },
            "content_type": { "type": "text" },
            "format": { "type": "text" },
            "language": { "type": "text" }
          }
        },
        "content": {
          "type": "semantic_text",
          "inference_id": ".multilingual-e5-small-elasticsearch"
        }
      }
    }
  }'
echo ""
echo "✅ Index created: cm_documents"
echo "--------------------------------------------"
echo "📄 Mappings include: semantic_text + attachment fields"
echo ""

# Step 4: Ingest all files from local folder base64-encoded as JSON files
LOCAL_FOLDER="./local_documents"

if [ ! -d "$LOCAL_FOLDER" ]; then
  echo "❌ Directory $LOCAL_FOLDER not found."
  exit 1
fi

echo "📥 Ingesting documents from folder '$LOCAL_FOLDER' into 'cm_documents' index using pipeline..."

for file in "$LOCAL_FOLDER"/*; do
  if [ -f "$file" ]; then
    echo "➡️ Ingesting file: $file"
    
    BASE64_CONTENT=$(base64 -w 0 "$file")
    
    TEMP_JSON=$(mktemp)
    echo "{\"data\":\"$BASE64_CONTENT\"}" > "$TEMP_JSON"
    
    curl --location "http://localhost:9200/cm_documents/_doc?pipeline=lccm" \
      --header "Content-Type: application/json" \
      --header "Authorization: Basic $AUTH_HEADER" \
      --data-binary @"$TEMP_JSON"
    
    if [ $? -eq 0 ]; then
      echo "✅ Ingested $file"
    else
      echo "❌ Failed to ingest $file"
    fi
    
    rm "$TEMP_JSON"
    echo "--------------------------------------------"
  fi
done

echo "🚀 All documents ingested!"
echo "--------------------------------------------"
echo "📂 Index: cm_documents"
echo "📌 Pipeline: lccm"
echo "🧠 Content: Embedded with multilingual-e5-small-elasticsearch"
echo ""
