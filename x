"use strict";

/**
 * HiddenDM for Kettu
 * Remapped from Enmity source
 */

const {
    modules,
    patcher,
    commands,
    settings,
    assets,
    common: { React, Flux, Dispatcher, Messages, Channels, Users, Toasts }
} = window.kettu; // Kettu's global entry point

const PLUGIN_ID = "HiddenDM";

// Helper to get Discord internal modules
const findModule = (filter) => modules.getByProps(...filter);
const MessageStore = modules.getByProps("getMessage", "getMessages");
const AckModule = modules.getByProps("bulkAck");

// Local Storage Management
const storage = {
    get: (key) => settings.get(PLUGIN_ID, key, "{}"),
    set: (key, val) => settings.set(PLUGIN_ID, key, JSON.stringify(val)),
};

const messageCache = JSON.parse(storage.get("fakeMessages"));

const injectFakeMessage = (channelId, messageObj) => {
    Dispatcher.dispatch({
        type: "MESSAGE_CREATE",
        channelId: channelId,
        message: {
            ...messageObj,
            state: "SENT",
            timestamp: new Date().toISOString(),
        },
        optimistic: false,
        isFakeHiddenDM: true // Custom flag to prevent loopbacks
    });
};

const HiddenDM = {
    name: "HiddenDM",
    description: "Create fake messages from any user in DMs",
    authors: [{ name: "dylan" }],
    version: "1.0.0",

    onStart() {
        // Register /dm command
        commands.registerCommand({
            name: "dm",
            description: "Create a fake message from any user",
            options: [
                {
                    name: "user",
                    type: 6, // USER type
                    description: "The user to impersonate",
                    required: true
                },
                {
                    name: "message",
                    type: 3, // STRING type
                    description: "Message content",
                    required: true
                }
            ],
            execute: (args, ctx) => {
                const userId = args.find(a => a.name === "user").value;
                const content = args.find(a => a.name === "message").value;
                const user = Users.getUser(userId);

                if (!user) {
                    Toasts.show({ content: "User not found!", type: "error" });
                    return;
                }

                const fakeMsg = {
                    id: (Date.now() * 1000).toString(),
                    content: content,
                    channel_id: ctx.channel.id,
                    author: {
                        id: user.id,
                        username: user.username,
                        discriminator: user.discriminator,
                        avatar: user.avatar,
                        bot: user.bot
                    }
                };

                // Save to local cache
                if (!messageCache[ctx.channel.id]) messageCache[ctx.channel.id] = [];
                messageCache[ctx.channel.id].push(fakeMsg);
                storage.set("fakeMessages", messageCache);

                injectFakeMessage(ctx.channel.id, fakeMsg);
            }
        });

        // Patch MessageStore to persist fake messages on scroll/reload
        patcher.after(MessageStore, "getMessages", (args, res) => {
            const channelId = args[0];
            const fakes = messageCache[channelId];
            if (fakes && res.messages) {
                // Merge fakes into the return array if not already present
                fakes.forEach(f => {
                    if (!res.messages.find(m => m.id === f.id)) {
                        res.messages.push(f);
                    }
                });
            }
            return res;
        });
    },

    onStop() {
        patcher.unpatchAll();
        commands.unregisterCommand("dm");
    }
};

// Register with Kettu
if (window.kettu && window.kettu.plugins) {
    window.kettu.plugins.register(HiddenDM);
}
