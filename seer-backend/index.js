const {initializeApp} = require("firebase-admin/app");

const {setGlobalOptions} = require("firebase-functions");
const {onRequest} = require("firebase-functions/https");
const {defineSecret} = require("firebase-functions/params");
const OpenAI = require("openai");

initializeApp();

const openAiApiKey = defineSecret("OPENAI_API_KEY");

const getOpenAiClient = () => {
  return new OpenAI({
    apiKey: openAiApiKey.value(),
  });
};

setGlobalOptions({maxInstances: 10});

exports.healthCheck = onRequest(
    {secrets: [openAiApiKey]},
    (req, res) => {
      res.status(200).json({
        status: "ok",
        service: "SEER Backend",
        openAiConfigured: Boolean(openAiApiKey.value()),
        openAiClientReady: Boolean(getOpenAiClient()),
      });
    },
);
