--[[
    Crab Attack 3

    -- Dependencies --

    Every library, class, and state the game uses is required here, so
    main.lua only needs one require. Add new files to this list as they
    are created.
]]

-- libraries
push = require 'lib/push'
Class = require 'lib/class'

-- global constants
require 'src/constants'

-- core classes
require 'src/Util'
require 'src/Logger'
require 'src/StateMachine'
require 'src/Settings'
require 'src/MusicManager'
require 'src/Timeline'
require 'src/DialogueBox'
require 'src/Background'
require 'src/Player'
require 'src/Shot'
require 'src/EnemyProjectile'
require 'src/LaserBeam'
require 'src/Pickup'
require 'src/BossPart'
require 'src/BossAttacks'
require 'src/Boss'
require 'src/MenuUI'
require 'src/VolumeControlsPanel'
require 'src/DebugOverlay'

-- game states
require 'src/states/BaseState'
require 'src/states/TitleState'
require 'src/states/VolumeControlsState'
require 'src/states/DetailsState'
require 'src/states/AboutState'
require 'src/states/PlayState'
