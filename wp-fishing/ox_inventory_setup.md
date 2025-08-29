# OX INVENTORY SETUP FOR WP-FISHING

## 1. Item Definitions

Copy the items from `itemlist.txt` to your `ox_inventory/data/items.lua` file.

## 2. Item Images

Place the following images in your `ox_inventory/web/images/` folder:
- catfish.png
- perch.png
- r_white_sturgeon.png
- r_bluegill.png
- o_white_seabass.png
- bonitosfish.png
- legendaryfish.png
- fishingrod.png
- basicrod.png
- advrod.png
- goldrod.png
- fishbait.png
- basicbait.png
- premiumbait.png
- fishinglicense.png
- water.png

## 3. Item Usage Registration

The script automatically registers item usage for fishing rods. Make sure the following items are marked as `useable = true` in your ox_inventory items:

```lua
["basicrod"] = {
    label = "Basit Olta",
    weight = 1,
    stack = false,
    close = true,
    useable = true,  -- Add this line
    description = "Başlangıç seviyesi balık oltası",
    client = {
        image = "basicrod.png"
    }
},

["advrod"] = {
    label = "Gelişmiş Olta",
    weight = 1,
    stack = false,
    close = true,
    useable = true,  -- Add this line
    description = "Orta seviye balık oltası, daha iyi şans",
    client = {
        image = "advrod.png"
    }
},

["goldrod"] = {
    label = "Altın Olta",
    weight = 1,
    stack = false,
    close = true,
    useable = true,  -- Add this line
    description = "Premium balık oltası, en yüksek şans",
    client = {
        image = "goldrod.png"
    }
},

["fishingrod"] = {
    label = "Balık Olta",
    weight = 1,
    stack = false,
    close = true,
    useable = true,  -- Add this line
    description = "Temel balık tutma oltası",
    client = {
        image = "fishingrod.png"
    }
}
```

## 4. Configuration

Make sure your `wp-fishing/shared/config.lua` has:
```lua
Config.InventorySystem = 'ox'
```

## 5. Testing

1. Restart both `ox_inventory` and `wp-fishing` resources
2. Give yourself items using admin commands:
   ```
   /giveitem [id] fishinglicense 1
   /giveitem [id] basicrod 1
   /giveitem [id] basicbait 5
   ```
3. Go to a fishing zone and use the rod from inventory

## 6. Troubleshooting

- If items don't appear, check that they're properly added to `ox_inventory/data/items.lua`
- If item usage doesn't work, make sure `useable = true` is set for rods
- If images don't show, verify they're in the correct folder and named correctly 