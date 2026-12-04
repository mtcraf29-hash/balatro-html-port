local function custom_challenges()
    local profile = G.PROFILES[G.SETTINGS.profile]
    profile.custom_challenges = profile.custom_challenges or {}
    return profile.custom_challenges
end

local function sync_custom_challenges()
    while G.CHALLENGES[#G.CHALLENGES] and G.CHALLENGES[#G.CHALLENGES].custom do
        table.remove(G.CHALLENGES)
    end
    for _, challenge in ipairs(custom_challenges()) do
        local copy = copy_table(challenge)
        copy.custom = true
        table.insert(G.CHALLENGES, copy)
    end
end

local original_challenge_list = G.UIDEF.challenge_list
G.UIDEF.challenge_list = function(...)
    sync_custom_challenges()
    return original_challenge_list(...)
end

local original_challenge_list_page = G.UIDEF.challenge_list_page
G.UIDEF.challenge_list_page = function(...)
    local definition = original_challenge_list_page(...)
    definition.nodes[#definition.nodes + 1] = {
        n = G.UIT.R,
        config = {align = "cm", padding = 0.05},
        nodes = {
            UIBox_button({
                button = "custom_challenge_new",
                label = {"Create Challenge"},
                minw = 3.8,
                minh = 0.6,
                scale = 0.4,
                colour = G.C.BLUE
            })
        }
    }
    return definition
end

local original_main_menu_buttons = create_UIBox_main_menu_buttons
create_UIBox_main_menu_buttons = function(...)
    G.SETTINGS.free_rerolls = G.SETTINGS.free_rerolls == true
    G.SETTINGS.negative_shop_jokers = G.SETTINGS.negative_shop_jokers == true
    G.SETTINGS.item_pool_filter_enabled = G.SETTINGS.item_pool_filter_enabled == true
    local definition = original_main_menu_buttons(...)
    local function find_main_button_row(node)
        if type(node) ~= "table" then return nil end
        if node.config and node.config.mid then return node end
        for _, child in pairs(node.nodes or {}) do
            local result = find_main_button_row(child)
            if result then return result end
        end
    end

    local main_button_row = find_main_button_row(definition)
    if main_button_row then
        main_button_row.config.padding = 0.1
        for _, child in pairs(main_button_row.nodes or {}) do
            if child.n == G.UIT.R and child.config then
                child.config.padding = 0.04
            end
        end
    end
    return definition
end

local modifier_fields = {
    {key = "dollars", label = "Starting dollars", min = -999, max = 999},
    {key = "hands", label = "Hands", min = 0, max = 99},
    {key = "discards", label = "Discards", min = 0, max = 99},
    {key = "joker_slots", label = "Joker slots", min = 0, max = 99},
    {key = "consumable_slots", label = "Consumable slots", min = 0, max = 99},
    {key = "hand_size", label = "Hand size", min = 1, max = 99},
    {key = "reroll_cost", label = "Reroll cost", min = 0, max = 99}
}

local rule_fields = {
    {key = "no_reward", label = "No blind rewards"},
    {key = "no_extra_hand_money", label = "No money for unused hands"},
    {key = "no_interest", label = "No interest"},
    {key = "no_shop_jokers", label = "No Jokers in the shop"},
    {key = "inflation", label = "Prices increase"},
    {key = "chips_dollar_cap", label = "Score capped by money"},
    {key = "debuff_played_cards", label = "Played cards are debuffed"}
}

local categories = {
    {label = "Ban: Jokers", pool = "Joker", kind = "bans"},
    {label = "Ban: Tarots", pool = "Tarot", kind = "bans"},
    {label = "Ban: Planets", pool = "Planet", kind = "bans"},
    {label = "Ban: Vouchers", pool = "Voucher", kind = "bans"},
    {label = "Start: Jokers", pool = "Joker", kind = "jokers"},
    {label = "Start: Consumables", pool = "Tarot_Planet", kind = "consumeables"},
    {label = "Start: Vouchers", pool = "Voucher", kind = "vouchers"}
}

local function editor_state()
    G.CUSTOM_CHALLENGE_EDITOR = G.CUSTOM_CHALLENGE_EDITOR or {}
    return G.CUSTOM_CHALLENGE_EDITOR
end

local function selected_category(state)
    return categories[state.category or 1]
end

local function category_pool(category)
    if category.pool == "Tarot_Planet" then
        local pool = {}
        for _, set in ipairs({"Tarot", "Planet"}) do
            for _, center in ipairs(G.P_CENTER_POOLS[set] or {}) do
                pool[#pool + 1] = center
            end
        end
        table.sort(pool, function(a, b) return a.order < b.order end)
        return pool
    end
    return G.P_CENTER_POOLS[category.pool] or {}
end

local function deck_options()
    local options = {"Challenge Deck"}
    local decks = {}
    for _, back in ipairs(G.P_CENTER_POOLS.Back or {}) do
        if back.unlocked and back.name ~= "Challenge Deck" then
            decks[#decks + 1] = back
        end
    end
    table.sort(decks, function(a, b) return a.order < b.order end)
    for _, back in ipairs(decks) do
        options[#options + 1] = back.name
    end
    return options
end

local function center_label(center)
    return localize({type = "name_text", set = center.set, key = center.key}) or center.name or center.key
end

local function selected_items(state, category)
    local target = category.kind == "bans" and state.bans or state.starts[category.kind]
    return target or {}
end

local function enabled_keys(items)
    local keys = {}
    for key, enabled in pairs(items) do
        if enabled then keys[#keys + 1] = key end
    end
    table.sort(keys)
    return keys
end

local rank_options = {
    {key = "2", label = "2"}, {key = "3", label = "3"}, {key = "4", label = "4"},
    {key = "5", label = "5"}, {key = "6", label = "6"}, {key = "7", label = "7"},
    {key = "8", label = "8"}, {key = "9", label = "9"}, {key = "T", label = "10"},
    {key = "J", label = "Jack"}, {key = "Q", label = "Queen"},
    {key = "K", label = "King"}, {key = "A", label = "Ace"}
}

local suit_options = {
    {key = "S", label = "Spades"},
    {key = "H", label = "Hearts"},
    {key = "C", label = "Clubs"},
    {key = "D", label = "Diamonds"}
}

local function default_deck_cards()
    local cards = {}
    for _, suit in ipairs({"C", "D", "H", "S"}) do
        for _, rank in ipairs(rank_options) do
            local key = suit .. "_" .. rank.key
            if not G.P_CARDS[key] then error("Missing base playing card: " .. key) end
            cards[#cards + 1] = {s = suit, r = rank.key}
        end
    end
    return cards
end

local function challenge_deck_cards(state)
    state.deck_cards = state.deck_cards or default_deck_cards()
    return state.deck_cards
end

function G.UIDEF.custom_challenge_picker()
    local state = editor_state()
    local category = selected_category(state)
    local pool = category_pool(category)
    local page_size = 4
    local page_count = math.max(1, math.ceil(#pool / page_size))
    state.page = math.max(1, math.min(state.page or 1, page_count))
    local items = {}

    for index = (state.page - 1) * page_size + 1, math.min(state.page * page_size, #pool) do
        local center = pool[index]
        items[#items + 1] = create_toggle({
            label = center_label(center),
            label_scale = 0.32,
            w = 6,
            h = 0.35,
            scale = 0.72,
            ref_table = selected_items(state, category),
            ref_value = center.key
        })
    end

    if #items == 0 then
        items[1] = {n = G.UIT.T, config = {text = "No items available", scale = 0.32, colour = G.C.UI.TEXT_LIGHT}}
    end

    local selected_count = #enabled_keys(selected_items(state, category))

    return {
        n = G.UIT.ROOT,
        config = {align = "cm", colour = G.C.CLEAR, padding = 0.02},
        nodes = {
            {n = G.UIT.R, config = {align = "cm", padding = 0.02}, nodes = {
                {n = G.UIT.T, config = {
                    text = category.label .. "  |  " .. selected_count .. " selected",
                    scale = 0.32,
                    colour = G.C.UI.TEXT_LIGHT
                }}
            }},
            {n = G.UIT.C, config = {align = "cm", padding = 0}, nodes = items},
            {n = G.UIT.R, config = {align = "cm", padding = 0.02}, nodes = {
                UIBox_button({
                    button = "custom_challenge_page",
                    label = {"<"},
                    ref_table = {direction = -1},
                    minw = 0.65,
                    minh = 0.4,
                    scale = 0.3
                }),
                {n = G.UIT.T, config = {text = "Page " .. state.page .. "/" .. page_count, scale = 0.3, colour = G.C.UI.TEXT_LIGHT}},
                UIBox_button({
                    button = "custom_challenge_page",
                    label = {">"},
                    ref_table = {direction = 1},
                    minw = 0.65,
                    minh = 0.4,
                    scale = 0.3
                })
            }}
        }
    }
end

local function refresh_picker()
    local picker = G.OVERLAY_MENU and G.OVERLAY_MENU:get_UIE_by_ID("custom_challenge_picker")
    if not picker then return end
    if picker.config.object then picker.config.object:remove() end
    picker.config.object = UIBox({
        definition = G.UIDEF.custom_challenge_picker(),
        config = {offset = {x = 0, y = 0}, align = "cm", parent = picker}
    })
end

function G.UIDEF.custom_challenge_editor()
    local state = editor_state()
    local category_options = {}
    for _, category in ipairs(categories) do
        category_options[#category_options + 1] = category.label
    end
    local available_decks = deck_options()

    local function settings_tab()
        local selected_deck = 1
        for index, name in ipairs(available_decks) do
            if name == state.deck then selected_deck = index end
        end

        local modifier_rows = {}
        for index = 1, #modifier_fields, 2 do
            local cells = {}
            for offset = 0, 1 do
                local field = modifier_fields[index + offset]
                if field then
                    cells[#cells + 1] = {
                        n = G.UIT.C,
                        config = {align = "cm", minw = 3.25, padding = 0.025, colour = G.C.L_BLACK, r = 0.08},
                        nodes = {
                            {n = G.UIT.R, config = {align = "cm", padding = 0.005}, nodes = {
                                {n = G.UIT.T, config = {text = field.label, scale = 0.32, colour = G.C.UI.TEXT_LIGHT}}
                            }},
                            {n = G.UIT.R, config = {align = "cm", padding = 0.005}, nodes = {
                                create_text_input({
                                    ref_table = state,
                                    ref_value = field.key,
                                    max_length = field.min < 0 and 4 or 2,
                                    text_scale = 0.32,
                                    w = 1.8,
                                    h = 0.42,
                                    prompt_text = tostring(field.min) .. "-" .. tostring(field.max)
                                })
                            }}
                        }
                    }
                end
            end

            modifier_rows[#modifier_rows + 1] = {
                n = G.UIT.R,
                config = {align = "cm", padding = 0.015},
                nodes = cells
            }
        end

        return {
            n = G.UIT.ROOT,
            config = {align = "cm", colour = G.C.CLEAR},
            nodes = {
                {n = G.UIT.R, config = {align = "cm", padding = 0.02}, nodes = {
                    {n = G.UIT.T, config = {text = "Deck", scale = 0.36, colour = G.C.UI.TEXT_LIGHT}},
                    create_option_cycle({
                        options = available_decks,
                        current_option = selected_deck,
                        opt_callback = "custom_challenge_deck",
                        colour = G.C.RED,
                        w = 5,
                        h = 0.55,
                        scale = 0.58
                    }),
                    UIBox_button({
                        button = "custom_challenge_open_deck",
                        label = {"Edit Deck (" .. #challenge_deck_cards(state) .. ")"},
                        minw = 2.4,
                        minh = 0.5,
                        scale = 0.3,
                        colour = G.C.BLUE
                    })
                }},
                {n = G.UIT.C, config = {align = "cm", padding = 0.025, colour = G.C.L_BLACK, r = 0.1}, nodes = {
                    {n = G.UIT.C, config = {align = "cm", padding = 0.01}, nodes = modifier_rows}
                }}
            }
        }
    end

    local function rules_tab()
        local rule_rows = {}
        for _, field in ipairs(rule_fields) do
            rule_rows[#rule_rows + 1] = create_toggle({
                label = field.label,
                label_scale = 0.32,
                w = 5.5,
                h = 0.35,
                scale = 0.62,
                ref_table = state.rules,
                ref_value = field.key
            })
        end
        return {
            n = G.UIT.ROOT,
            config = {align = "cm", colour = G.C.CLEAR},
            nodes = {
                {n = G.UIT.R, config = {align = "cm", padding = 0.02}, nodes = {
                    {n = G.UIT.C, config = {align = "cm", padding = 0.025, colour = G.C.L_BLACK, r = 0.1}, nodes = {
                        {n = G.UIT.C, config = {align = "cm", padding = 0.01}, nodes = rule_rows}
                    }}
                }}
            }
        }
    end

    local function cards_tab()
        return {
            n = G.UIT.ROOT,
            config = {align = "cm", colour = G.C.CLEAR},
            nodes = {
                {n = G.UIT.R, config = {align = "cm", padding = 0.02}, nodes = {
                    create_option_cycle({
                        id = "custom_challenge_category",
                        options = category_options,
                        current_option = state.category or 1,
                        opt_callback = "custom_challenge_category",
                        colour = G.C.RED,
                        w = 6,
                        h = 0.55,
                        scale = 0.58
                    })
                }},
                {n = G.UIT.O, config = {
                    id = "custom_challenge_picker",
                    object = UIBox({
                        definition = G.UIDEF.custom_challenge_picker(),
                        config = {offset = {x = 0, y = 0}}
                    })
                }}
            }
        }
    end

    return create_UIBox_generic_options({
        back_func = "challenge_list",
        contents = {
            {n = G.UIT.R, config = {align = "cm", padding = 0.03}, nodes = {
                create_text_input({
                    ref_table = state,
                    ref_value = "name",
                    max_length = 24,
                    w = 4.6,
                    h = 0.55,
                    prompt_text = "Challenge name"
                }),
                create_text_input({
                    ref_table = state,
                    ref_value = "seed",
                    max_length = 8,
                    all_caps = true,
                    w = 2.2,
                    h = 0.55,
                    prompt_text = "Seed (optional)"
                })
            }},
            {n = G.UIT.R, config = {align = "cm"}, nodes = {
                create_tabs({tabs = {
                    {
                        label = "Settings",
                        chosen = true,
                        tab_definition_function = settings_tab
                    },
                    {
                        label = "Rules",
                        tab_definition_function = rules_tab
                    },
                    {
                        label = "Cards",
                        tab_definition_function = cards_tab
                    }
                }, tab_h = 4.2, padding = 0.02, scale = 0.72, text_scale = 0.37, no_shoulders = true})
            }},
            {n = G.UIT.R, config = {align = "cm", minh = 0.15}, nodes = {
                {n = G.UIT.T, config = {text = state.error or "", scale = 0.3, colour = G.C.RED}}
            }},
            {n = G.UIT.R, config = {align = "cm", padding = 0.03}, nodes = {
                UIBox_button({button = "custom_challenge_save", label = {"Save Challenge"}, minw = 3.5, minh = 0.62, scale = 0.38, colour = G.C.GREEN})
            }}
        },
        padding = 0.08
    })
end

local function card_option_cycle(spec, field, label, choices, bulk)
    local labels, values = {}, {}
    local current_value = spec[field] or ""
    if bulk then current_value = false end
    local current_option = 1
    for index, choice in ipairs(choices) do
        labels[index] = choice.label
        values[index] = choice.key
        if choice.key == current_value then current_option = index end
    end
    return create_option_cycle({
        label = label,
        options = labels,
        current_option = current_option,
        opt_callback = "custom_challenge_card_attribute",
        editor_attribute = field,
        editor_values = values,
        editor_bulk = bulk,
        w = 5,
        h = 0.55,
        scale = 0.62,
        colour = G.C.BLUE
    })
end

local function enhancement_choices()
    local choices = {{key = "", label = "Base"}}
    local centers = {}
    for _, center in ipairs(G.P_CENTER_POOLS.Enhanced or {}) do
        centers[#centers + 1] = center
    end
    table.sort(centers, function(a, b) return center_label(a) < center_label(b) end)
    for _, center in ipairs(centers) do
        choices[#choices + 1] = {key = center.key, label = center_label(center)}
    end
    return choices
end

local function card_editor_choices()
    local suits = {}
    for _, suit in ipairs(suit_options) do
        suits[#suits + 1] = {key = suit.key, label = suit.label}
    end

    local ranks = {}
    for _, rank in ipairs(rank_options) do
        ranks[#ranks + 1] = {key = rank.key, label = rank.label}
    end

    return {
        suit = suits,
        rank = ranks,
        enhancement = enhancement_choices(),
        edition = {
            {key = "", label = "Base"},
            {key = "foil", label = "Foil"},
            {key = "holo", label = "Holographic"},
            {key = "polychrome", label = "Polychrome"},
            {key = "negative", label = "Negative"}
        },
        seal = {
            {key = "", label = "None"},
            {key = "Gold", label = "Gold"},
            {key = "Red", label = "Red"},
            {key = "Blue", label = "Blue"},
            {key = "Purple", label = "Purple"}
        }
    }
end

function G.UIDEF.custom_challenge_deck_editor()
    local state = editor_state()
    local cards = challenge_deck_cards(state)
    local cards_by_suit = {S = {}, H = {}, C = {}, D = {}}
    for index, card in ipairs(cards) do
        local suit_cards = cards_by_suit[card.s]
        if not suit_cards then error("Unknown custom deck suit: " .. tostring(card.s)) end
        suit_cards[#suit_cards + 1] = index
    end

    local contents = {
        {n = G.UIT.R, config = {align = "cm", padding = 0.04}, nodes = {
            {n = G.UIT.T, config = {text = #cards .. " cards", scale = 0.38, colour = G.C.UI.TEXT_LIGHT}},
            UIBox_button({
                button = "custom_challenge_add_deck_card",
                label = {"Add"},
                minw = 1.8,
                minh = 0.55,
                scale = 0.34,
                colour = G.C.GREEN
            }),
            UIBox_button({
                button = "custom_challenge_open_bulk_editor",
                label = {"Edit All"},
                minw = 2,
                minh = 0.55,
                scale = 0.34,
                colour = G.C.BLUE
            })
        }},
        {n = G.UIT.R, config = {align = "cm", padding = 0.015}, nodes = {
            {n = G.UIT.T, config = {text = "Right-click to edit | C copies | R deletes", scale = 0.32, colour = G.C.UI.TEXT_LIGHT}}
        }}
    }

    for _, suit in ipairs({"S", "H", "C", "D"}) do
        local suit_cards = cards_by_suit[suit]
        if #suit_cards > 0 then
            local area = CardArea(
                G.ROOM.T.x + 0.2 * G.ROOM.T.w / 2,
                G.ROOM.T.h,
                6.5 * G.CARD_W,
                0.6 * G.CARD_H,
                {card_limit = #suit_cards, type = "title", view_deck = true, highlight_limit = 0, card_w = G.CARD_W * 0.7, draw_layers = {"card"}}
            )
            for _, index in ipairs(suit_cards) do
                local spec = cards[index]
                local base = G.P_CARDS[spec.s .. "_" .. spec.r]
                local center = G.P_CENTERS[spec.e or "c_base"]
                if not base then error("Unknown custom deck card: " .. tostring(spec.s) .. "_" .. tostring(spec.r)) end
                if not center then error("Unknown custom deck enhancement: " .. tostring(spec.e)) end
                local preview = Card(0, 0, G.CARD_W * 0.7, G.CARD_H * 0.7, base, center)
                if spec.d then preview:set_edition({[spec.d] = true}, true, true) end
                if spec.g then preview:set_seal(spec.g, true, true) end
                preview.custom_challenge_card_index = index
                preview.states.drag.can = false
                preview.T.x = area.T.x + area.T.w / 2
                preview.T.y = area.T.y
                preview:hard_set_T()
                area:emplace(preview)
            end
            contents[#contents + 1] = {
                n = G.UIT.R,
                config = {align = "cm", padding = 0},
                nodes = {{n = G.UIT.O, config = {object = area}}}
            }
        end
    end

    return create_UIBox_generic_options({
        back_func = "custom_challenge_return",
        padding = 0.05,
        contents = contents
    })
end

function G.UIDEF.custom_challenge_card_editor()
    local state = editor_state()
    local index = state.editing_card_index
    local spec = challenge_deck_cards(state)[index]
    if not spec then error("Custom challenge card no longer exists") end
    local choices = card_editor_choices()

    return create_UIBox_generic_options({
        back_func = "custom_challenge_return_to_deck",
        padding = 0.08,
        contents = {
            {n = G.UIT.R, config = {align = "cm", padding = 0.04}, nodes = {
                {n = G.UIT.T, config = {text = "Edit card " .. index, scale = 0.4, colour = G.C.UI.TEXT_LIGHT}}
            }},
            card_option_cycle(spec, "s", "Suit", choices.suit),
            card_option_cycle(spec, "r", "Rank", choices.rank),
            card_option_cycle(spec, "e", "Enhancement", choices.enhancement),
            card_option_cycle(spec, "d", "Edition", choices.edition),
            card_option_cycle(spec, "g", "Seal", choices.seal),
            {n = G.UIT.R, config = {align = "cm", padding = 0.05}, nodes = {
                UIBox_button({
                    button = "custom_challenge_delete_deck_card",
                    ref_table = {index = index},
                    label = {"Remove Card"},
                    minw = 3,
                    minh = 0.6,
                    scale = 0.38,
                    colour = G.C.RED
                })
            }}
        }
    })
end

function G.UIDEF.custom_challenge_bulk_card_editor()
    local choices = card_editor_choices()
    local function with_no_change(options)
        local all_options = {{key = false, label = "No change"}}
        for _, option in ipairs(options) do
            all_options[#all_options + 1] = option
        end
        return all_options
    end

    return create_UIBox_generic_options({
        back_func = "custom_challenge_return_to_deck",
        padding = 0.08,
        contents = {
            {n = G.UIT.R, config = {align = "cm", padding = 0.04}, nodes = {
                {n = G.UIT.T, config = {text = "Choose a value to apply it to every card.", scale = 0.38, colour = G.C.UI.TEXT_LIGHT}}
            }},
            card_option_cycle({}, "s", "Suit", with_no_change(choices.suit), true),
            card_option_cycle({}, "r", "Rank", with_no_change(choices.rank), true),
            card_option_cycle({}, "e", "Enhancement", with_no_change(choices.enhancement), true),
            card_option_cycle({}, "d", "Edition", with_no_change(choices.edition), true),
            card_option_cycle({}, "g", "Seal", with_no_change(choices.seal), true)
        }
    })
end

local function open_editor()
    G.FUNCS.overlay_menu({definition = G.UIDEF.custom_challenge_editor()})
end

G.FUNCS.custom_challenge_new = function()
    local starting = get_starting_params()
    local state = {
        name = "My Challenge",
        seed = "",
        deck = "Challenge Deck",
        rules = {},
        bans = {},
        deck_cards = default_deck_cards(),
        starts = {jokers = {}, consumeables = {}, vouchers = {}},
        category = 1,
        page = 1,
        error = nil
    }
    for _, field in ipairs(modifier_fields) do
        state[field.key] = tostring(starting[field.key] or 0)
    end
    G.CUSTOM_CHALLENGE_EDITOR = state
    open_editor()
end

G.FUNCS.custom_challenge_category = function(args)
    local state = editor_state()
    state.category = args.cycle_config.current_option
    state.page = 1
    refresh_picker()
end

G.FUNCS.custom_challenge_deck = function(args)
    G.CUSTOM_CHALLENGE_EDITOR.deck = deck_options()[args.cycle_config.current_option]
end

G.FUNCS.custom_challenge_page = function(e)
    local state = editor_state()
    state.page = (state.page or 1) + e.config.ref_table.direction
    refresh_picker()
end

local function open_challenge_deck_editor()
    local state = editor_state()
    state.deck_editor_open = true
    state.editing_card_index = nil
    G.FUNCS.overlay_menu({definition = G.UIDEF.custom_challenge_deck_editor()})
end

local function open_challenge_card_editor(index)
    local state = editor_state()
    if not challenge_deck_cards(state)[index] then
        error("Unknown custom challenge card index: " .. tostring(index))
    end
    state.deck_editor_open = false
    state.editing_card_index = index
    G.FUNCS.overlay_menu({definition = G.UIDEF.custom_challenge_card_editor()})
end

local function open_challenge_bulk_editor()
    local state = editor_state()
    state.deck_editor_open = false
    state.editing_card_index = nil
    G.FUNCS.overlay_menu({definition = G.UIDEF.custom_challenge_bulk_card_editor()})
end

G.FUNCS.custom_challenge_open_deck = function()
    open_challenge_deck_editor()
end

G.FUNCS.custom_challenge_return = function()
    local state = editor_state()
    state.deck_editor_open = false
    state.editing_card_index = nil
    open_editor()
end

G.FUNCS.custom_challenge_return_to_deck = function()
    open_challenge_deck_editor()
end

G.FUNCS.custom_challenge_edit_card = function(e)
    local index = e.config.index or (e.config.ref_table and e.config.ref_table.index)
    open_challenge_card_editor(index)
end

G.FUNCS.custom_challenge_add_deck_card = function()
    local state = editor_state()
    local cards = challenge_deck_cards(state)
    cards[#cards + 1] = {s = "S", r = "2"}
    open_challenge_card_editor(#cards)
end

G.FUNCS.custom_challenge_open_bulk_editor = function()
    open_challenge_bulk_editor()
end

G.FUNCS.custom_challenge_copy_deck_card = function(e)
    local index = e.config.index
    local cards = challenge_deck_cards(editor_state())
    local original = cards[index]
    if not original then error("Unknown custom challenge card index: " .. tostring(index)) end
    table.insert(cards, index + 1, {
        s = original.s,
        r = original.r,
        e = original.e,
        d = original.d,
        g = original.g
    })
    open_challenge_deck_editor()
end

G.FUNCS.custom_challenge_delete_deck_card = function(e)
    local state = editor_state()
    local index = e.config.ref_table.index
    local cards = challenge_deck_cards(state)
    if not cards[index] then error("Unknown custom challenge card index: " .. tostring(index)) end
    table.remove(cards, index)
    open_challenge_deck_editor()
end

G.FUNCS.custom_challenge_card_attribute = function(args)
    local state = editor_state()
    local config = args.cycle_config
    local field = config.editor_attribute
    if field ~= "s" and field ~= "r" and field ~= "e" and field ~= "d" and field ~= "g" then
        error("Unknown custom challenge card attribute: " .. tostring(field))
    end
    local value = config.editor_values[args.to_key]
    if config.editor_bulk then
        if value == false then return end
        for _, card in ipairs(challenge_deck_cards(state)) do
            card[field] = value ~= "" and value or nil
        end
        return
    end
    local index = state.editing_card_index
    local spec = index and challenge_deck_cards(state)[index]
    if not spec then error("Custom challenge card no longer exists") end
    spec[field] = value ~= "" and value or nil
end

local function hovered_challenge_card(controller)
    local target = controller.cursor_hover and controller.cursor_hover.target
    if target and target.custom_challenge_card_index then return target end
    target = controller.hovering and controller.hovering.target
    if target and target.custom_challenge_card_index then return target end
end

local original_right_click = Controller.queue_R_cursor_press
Controller.queue_R_cursor_press = function(self, x, y)
    local target = hovered_challenge_card(self)
    local state = G.CUSTOM_CHALLENGE_EDITOR
    if not self.locks.frame and state and state.deck_editor_open and target and target.custom_challenge_card_index then
        G.FUNCS.custom_challenge_edit_card({config = {index = target.custom_challenge_card_index}})
        return
    end
    return original_right_click(self, x, y)
end

local original_key_press_update = Controller.key_press_update
Controller.key_press_update = function(self, key, dt)
    local state = G.CUSTOM_CHALLENGE_EDITOR
    if not self.locks.frame and not self.text_input_hook and state and state.deck_editor_open and (key == "c" or key == "r") then
        local target = hovered_challenge_card(self)
        local index = target and target.custom_challenge_card_index
        if index then
            if key == "c" then
                G.FUNCS.custom_challenge_copy_deck_card({config = {index = index}})
            else
                G.FUNCS.custom_challenge_delete_deck_card({config = {ref_table = {index = index}}})
            end
            return
        end
    end
    return original_key_press_update(self, key, dt)
end

G.FUNCS.custom_challenge_save = function()
    local state = editor_state()
    local name = (state.name or ""):match("^%s*(.-)%s*$")
    if name == "" then
        state.error = "Enter a challenge name."
        open_editor()
        return
    end
    if #challenge_deck_cards(state) == 0 then
        state.error = "Add at least one card to the starting deck."
        open_editor()
        return
    end

    local modifiers = {}
    for _, field in ipairs(modifier_fields) do
        local value = tonumber(state[field.key])
        if not value or value % 1 ~= 0 or value < field.min or value > field.max then
            state.error = field.label .. " must be a whole number from " .. field.min .. " to " .. field.max .. "."
            open_editor()
            return
        end
        modifiers[#modifiers + 1] = {id = field.key, value = value}
    end

    local selected_jokers, selected_consumeables = 0, 0
    for _, enabled in pairs(state.starts.jokers) do
        if enabled then selected_jokers = selected_jokers + 1 end
    end
    for _, enabled in pairs(state.starts.consumeables) do
        if enabled then selected_consumeables = selected_consumeables + 1 end
    end
    if selected_jokers > tonumber(state.joker_slots) then
        state.error = "Starting Jokers cannot exceed the Joker slot limit."
        open_editor()
        return
    end
    if selected_consumeables > tonumber(state.consumable_slots) then
        state.error = "Starting consumables cannot exceed the consumable slot limit."
        open_editor()
        return
    end

    local custom_rules = {}
    for _, field in ipairs(rule_fields) do
        if state.rules[field.key] then
            custom_rules[#custom_rules + 1] = {id = field.key}
        end
    end
    if state.seed and state.seed ~= "" then
        custom_rules[#custom_rules + 1] = {id = "set_seed", value = state.seed}
    end

    local restrictions = {banned_cards = {}, banned_tags = {}, banned_other = {}}
    for key, enabled in pairs(state.bans) do
        if enabled then restrictions.banned_cards[#restrictions.banned_cards + 1] = {id = key} end
    end
    table.sort(restrictions.banned_cards, function(a, b) return a.id < b.id end)

    local custom_list = custom_challenges()
    local challenge = {
        name = name,
        id = "c_custom_" .. tostring(os.time()) .. "_" .. tostring(#custom_list + 1),
        rules = {modifiers = modifiers, custom = custom_rules},
        restrictions = restrictions,
        deck = {type = state.deck or "Challenge Deck", cards = copy_table(challenge_deck_cards(state))}
    }

    for _, key in ipairs(enabled_keys(state.starts.jokers)) do
        challenge.jokers = challenge.jokers or {}
        challenge.jokers[#challenge.jokers + 1] = {id = key}
    end
    for _, key in ipairs(enabled_keys(state.starts.consumeables)) do
        challenge.consumeables = challenge.consumeables or {}
        challenge.consumeables[#challenge.consumeables + 1] = {id = key}
    end
    for _, key in ipairs(enabled_keys(state.starts.vouchers)) do
        challenge.vouchers = challenge.vouchers or {}
        challenge.vouchers[#challenge.vouchers + 1] = {id = key}
    end

    custom_list[#custom_list + 1] = challenge
    G:save_settings()
    sync_custom_challenges()
    G.FUNCS.challenge_list({config = {id = "challenge_list"}})
end

G.FUNCS.start_challenge_run = function(e)
    if G.OVERLAY_MENU then G.FUNCS.exit_overlay_menu() end
    local challenge = G.CHALLENGES[e.config.id]
    local seed
    for _, rule in ipairs(challenge.rules and challenge.rules.custom or {}) do
        if rule.id == "set_seed" then seed = rule.value end
    end
    G.FUNCS.start_run(e, {stake = 1, challenge = challenge, seed = seed})
end
