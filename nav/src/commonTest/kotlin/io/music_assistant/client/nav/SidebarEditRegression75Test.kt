@file:OptIn(androidx.compose.ui.test.ExperimentalTestApi::class)
package io.music_assistant.client.nav

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Home
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.*
import androidx.compose.ui.test.*
import kotlin.test.*

class SidebarEditRegression75Test {
    @Test fun pencilOpensEditingAfterParentRecompositionAndSubmitsCheckedItems() = runComposeUiTest {
        var generation by mutableIntStateOf(0)
        var submitted: List<String>? = null
        setContent {
            val currentGeneration = generation
            MaterialTheme {
                AdaptiveNavigationBarLayout(
                    appName = "Music Assistant",
                    sections = listOf(Section("Library", listOf(
                        NavigationItem(false, onClick = { generation = currentGeneration + 1 }, icon = Icons.Default.Home,
                            label = "Albums", editable = true, id = "albums"),
                        NavigationItem(false, onClick = { generation = currentGeneration + 1 }, icon = Icons.Default.Home,
                            label = "Artists", enabled = false, editable = true, id = "artists"),
                    ))),
                    drawInitiallyOpen = true, menuLabel = "Menu", moreLabel = "More",
                    onEdited = { submitted = it }, content = { _, _ -> },
                )
            }
        }
        waitForIdle()
        runOnIdle { generation++ } // navigationItems recreates callbacks every recomposition
        onNodeWithTag("sidebar-edit-toggle").performClick()
        onNodeWithTag("sidebar-edit-checkbox-artists").assertIsOff().performClick()
        onNodeWithTag("sidebar-edit-checkbox-artists").assertIsOn()
        runOnIdle { generation++ }
        onNodeWithTag("sidebar-edit-checkbox-artists").assertIsOn()
        onNodeWithTag("sidebar-edit-toggle").performClick()
        runOnIdle { assertEquals(listOf("albums", "artists"), submitted) }
    }
}
