# AI Camp OpenSearch RAG Agents Demo

This project targets OpenSearch 3.8 and any Kafka version on Aiven.

## Installation

Prerequisites:

- Python 3.10 or newer (the demo scripts use only the standard library)
- Access to an OpenSearch 3.8 service
- Access to a Kafka Service
- Make an account on [Aiven](https://console.aiven.io/?utm_source=meetup&utm_medium=display&utm_campaign=fy27_aicamp&utm_content=ny_meetup).

### Setting up OpenSearch and Kafka

You'll need an OpenSearch service, preferably Businesss-4 or Higher. If you are signing up for the first time, you'll likely be directed to the free tier of OpenSearch. To change to a Business (i.e. Multi-Node) plan, Click "Customize Plan and Cloud". This will also give more freedom to choose which Hyperscaler to run on. For this workshop, the choice does not matter, take your pick of Cloud/Region.

**Note** - The Default OpenSearch version is 3.6, for this workshop you'll need 3.8. Ideally you would set this during the creation, but it can be fixed later.

For Kafka, you'll want to setup a professional-1 cluster. Preferably on the same region as your OpenSearch cluster. You will also need a Kafka Connect service, which can just be a single node. Create this through the Kafka Service, under Manage Stream -> Connectors on the side bar. The Startup-1 plan is ideal. Once it's creating, attach it to the Kafka service. In the Kafka Service, Manage Stream -> Integrations -> Kafka Connect -> Existing service -> What you just created.

OpenSearch will be needed for the first steps, Kafka won't be needed until later. It will take 5 minutes or so for the OpenSearch and Kafka Clusters to spin up.

From the project directory, create the local configuration:

```bash
cp .env.example .env
```

Fill out the following fields:
 - `OPENSEARCH_URL` -> You can find this in the Aiven Console, under your OpenSearch service. It should be formatted as https://<hostname>:<port>
 - `OPENSEARCH_PASSWORD` -> Also in the connection information section for your OpenSearch service.
 - `LLM_API_KEY` -> Provided by the Instructor, If you are doing this on your own in the future, found under AI Gateway on the left sidebar.

then verify the demo
configuration with:

```bash
python3 scripts/local_model.py selected
```

## Local embedding model

**Note** - Local and Remote used from here on out refer to models run locally **on the OpenSearch cluster** vs models run on other providers. Nothing is running locally on the machine you are doing this workshop on. 

The embedding model has been pre-populated in your .env file as well. It will run locally on the OpenSearch cluster.

```dotenv
LOCAL_MODEL_NAME=huggingface/sentence-transformers/multi-qa-MiniLM-L6-cos-v1
```

The model catalog supplies the corresponding version, format, function, and
vector dimension, so they do not need to be duplicated in your `.env`.

```bash
# Show supported dense embedding models
python3 scripts/local_model.py catalog

# Show the selected model and derived metadata
python3 scripts/local_model.py selected

# Show models currently registered in the cluster
python3 scripts/local_model.py cluster
# This should return [] (empty set)
```
Before we try to register the model, we need to nodes for it to run on. Some Aiven clusters have dedicated ML nodes, but for this workshop we'll use shared nodes. We need to enable this first.

In the Aiven Console, in the OpenSearch service, Choose Service Settings on the sidebar, and scroll down to Advanced Configuration. 
1. Configure.
2. Add Configuration Option.
3. Find `opensearch.ml_commons_only_run_on_ml_node`
4. Select value `disabled`
5. Save Configuration.

**Note** - `provision` changes cluster state and can take several minutes while the model
artifact is downloaded and loaded into native memory.

```bash
# Register the selected model without deploying it
python3 scripts/local_model.py register

# Register if necessary, then deploy it to an ML node
python3 scripts/local_model.py provision

# Run inference and verify the returned vector dimension
python3 scripts/local_model.py test --text "How does hybrid search work?"
```

If you get `Memory Circuit Breaker is open, please check your resources!` you should be able to wait a minute and try again. If this does not work after a few tries, you can move up to a Business-8 plan which has larger nodes.

## Configure the Aiven AI Gateway

The connector uses Aiven AI Gateway's OpenAI-compatible API with `inkling-2-mini`. There are other options available to choose from.

```dotenv
LLM_BASE_URL=https://ai.aiven.io/v1
LLM_MODEL_NAME=inkling-2-mini
LLM_API_KEY=<SECRET HERE>
```

The gateway key is sent once when the connector is created and is encrypted in
the ML Commons connector index. Prediction requests contain only the prompt and
model parameters.

Before provisioning, add the endpoint to the Aiven service's **Advanced
configuration**.

In the Aiven Console, in the OpenSearch service, Choose Service Settings on the sidebar, and scroll down to Advanced Configuration. 
1. Configure.
2. Add Configuration Option.
3. Find `opensearch.ml_commons_trusted_connector_endpoints_regex`
4. Fill in the Field with this regex `^https://ai\.aiven\.io/v1/.*$`
5. Save Configuration.

**Note** - If you want to add more patterns here, append them, because replacing it removes the existing regex.

Then verify each boundary separately:

```bash
# Call the OpenAI-compatible endpoint directly
python3 scripts/remote_llm.py endpoint-test

# Create the encrypted connector, register the remote model, and deploy it
python3 scripts/remote_llm.py provision

# Call the LLM through OpenSearch ML Commons
python3 scripts/remote_llm.py test --prompt "Explain RRF in one sentence."
```

OpenSearch Dashboards shows both models responding: the local
`multi-qa-MiniLM-L6-cos-v1` embedding model and the external
`inkling-2-mini` model connected through Aiven AI Gateway.

![Local embedding and remote LLM models responding in OpenSearch Dashboards](img/local_and_remote_models.png)

## Deterministic RAG agent

Build the small documentation knowledge base using the local embedding model:

```bash
python3 scripts/knowledge_base.py rebuild
python3 scripts/knowledge_base.py search \
  --query "Why should local models run on dedicated ML nodes?"
```

Register a `conversational_flow` agent whose fixed sequence is
`VectorDBTool -> MLModelTool`, then run an initial and follow-up question using
the same conversation memory:

```bash
python3 scripts/deterministic_agent.py provision

python3 scripts/deterministic_agent.py ask \
  --question "How are connector credentials protected?"
```

The demo returns the answer, source URL, memory ID, model name, and token usage.

### Demo UI

The localhost-only UI calls the same registered agent while also comparing
BM25, dense vector, and hybrid RRF retrieval for the submitted question:

```bash
python3 scripts/demo_ui.py
```

Open http://127.0.0.1:8080. The server reads credentials from `.env`; no
OpenSearch or gateway credentials are sent to browser JavaScript. Keep using
the existing CLI commands when you want to demonstrate the API-oriented path.

The first question retrieves indexed documentation and produces a grounded
answer with its source, model, token usage, and execution time:

![A grounded answer to the first demo question](img/agent_demo_question_1.png)

The follow-up reuses the same OpenSearch conversation memory, allowing the
agent to understand what “that” refers to and summarize the previous answer:

![A follow-up answer using conversation memory](img/agent_demo_question_2_with_memory.png)

The **Out of domain** shortcut asks, “What is the weather in Vienna now?” Since
the document index contains no current weather data, the grounded agent says
that it does not know instead of inventing an answer:

![The agent refusing an out-of-domain weather question](img/agent_demo_question_out_of_domain.png)

### A closer look at our agent config.
If we now look at the deterministic_agent.py, we can see on line 69, we’re creating a specific type of agent, a conversational flow agent.

In the [OpenSearch docs](https://docs.opensearch.org/latest/ml-commons-plugin/agents-tools/agents/index/ ) for it, it specifically defines it as having a fixed flow, in this case, query the Index we created, and then synthesize using the external model (inkling-2-mini): 

We can also see that we are giving it access to the knowledge base we uploaded, and the remote model, including the prompt, which is all editable. Here we see why it returns exactly “I don't know based on the indexed documentation"

There are also other kinds of agents, with less firmly defined rules, I purposefully created the `scripts/playground_agent.py` for experimentation. To use it, you just need to replace the deterministic agent like so:

```bash
python3 scripts/playground_agent.py rebuild

python3 scripts/playground_agent.py ask \
  --question "How are connector credentials protected?"
```

To get back to the deterministic agent, do the same:

```bash
python3 scripts/deterministic_agent.py rebuild
```

## Adding Streamed Data to Our Dataset.

The cool thing about what we've set up so far, is that everything is handled by OpenSearch, including generating the embeddings for the data. This means anything that can write to opensearch, can write to our Index, and be added to the data that our agent has access to in real time. 

We could continue to use the direct inserts by calling the opensearch API, but adding kafka to the mix adds a way to buffer these inserts, especially on our small cluster. And we can use the OpenSearch Kafka Connect Sink to drop them right into our index from the Kafka Topic.

For the most generic solution, we're going to use the Kafka REST API to produce messages. First you'll need to enable that in the Aiven Console. In the Kafka Service -> Connection Information -> Apache Kafka REST -> Enable.

You'll need to fill out your `.env` file with these now.
  - `KAFKA_URL` -> You can find this in the Aiven Console, under your Kafka service. It should be formatted as https://<hostname>:<port>. **Use the Kafka REST port, not the standard Kafka one.**
  - `KAFKA_PASSWORD` -> Also in the connection information section of your kafka service, below the Host/Port/Username 

Create a topic for us to use in Kafka. Manage Stream -> Topics -> Create Topic.

 - Topic Name = `talk-docs`
 - Topic Type = `Classic`

Leave the rest as default.

### Setting up the Kafka Connector

Now we need to set up the kafka connector to read from out `talk-docs` topic and write into the OpenSearch Index. In the Aiven Console, go to the Connect service -> Connectors on the side bar -> Create New Connector.

Choose the **Opensearch sink** and get started. Rather than fill out individual fields, paste this into the Connector Configuration on the right, with the OpenSearch information filled in.

```
{
    "connection.username": "avnadmin",
    "connection.url": "https://<OpenSearch Hostname>:<Opensearch Port>",
    "connection.password": "<OpenSearch Password>",
    "name": "sink_talk_docs_json",
    "connector.class": "io.aiven.kafka.connect.opensearch.OpensearchSinkConnector",
    "tasks.max": "1",
    "schema.ignore": "true",
    "key.converter": "org.apache.kafka.connect.storage.StringConverter",
    "value.converter": "org.apache.kafka.connect.json.JsonConverter",
    "topics": "talk-docs",
    "type.name": "talk-docs",
    "value.converter.schemas.enable": "false"
}
```

You should be able to see the Green Lights, and Status = Running.

### Pushing Data into Kafka

Now we're going to push some data into our kafka topic:

```bash
python3 scripts/kafka_ingestion.py
```

### Testing the Results.

If that ran successfully, we should be able to see it in our Kafka Topic. In the Kafka Service:
1. Manage Stream -> Topics (Left Sidebar)
2. talk-docs
3. Messages (Top Right)
4. Fetch Messages
5. Flip the switch for `Decode from Base64`

And you should see the two new messages we produced.

Now head to Kafka Connect, and make sure there are no errors in the Running Connector we set up.

And then we can check our OpenSearch index to see if the data made it. In the OpenSearch service:
1. Connection Information, OpenSearch Dashboard tab.
2. Copy the Password
3. Click on the service URI, it'll open in a new tab.
4. Log in using `avnadmin` and the password from step 2.
5. Dismiss all the popups, and explore on your own.
6. On the left side menu, go to OpenSearch Plugins -> Query Workbench
7. Type or paste the SQL there:
```
select * from talk-docs
```
8. If all has gone well, you should see 14 Rows, the original 12 we loaded directly and two from Kafka.

Lastly, we can head back to our local webUI for the agent at http://127.0.0.1:8080/ and try asking about the weather in Vienna again. 

Now you might wonder why we want our opensearch advisor to know about the weather in Austria and Germany, the simple answer is because it's a demo. Feel free to replace the data in `data/daily_status.json` and `data/opensearch-docs.json` with anything else.

## TLS

The Aiven endpoint currently presents a certificate trusted by the operating
system's standard CA store, so no custom `OPENSEARCH_CA_CERT` is required.
TLS certificate and hostname verification remain enabled.
